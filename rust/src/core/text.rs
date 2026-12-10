//! 文本坐标与 offset↔(line,col) 换算（IDE 引擎的地基）。
//!
//! 契约（见 AGENTS.md，M2 起全线遵守）：
//! - 行 **0-based**；
//! - 列与 offset 一律以 **UTF-16 code unit** 计数（对齐 Flutter `TextPosition` 与多数
//!   LSP server），非 Rust 的 UTF-8 字节数；
//! - 所有坐标换算集中在此，Dart/上层不得各写一套。
//!
//! M2 的 `buffer` 会基于 ropey 维护文本，[LineIndex] 从文档快照构建后即可复用；
//! 本模块只依赖 `&str`，好让 buffer 尚未落地前也能独立测试。

// 坐标类型与行内换算已被 M2 buffer 使用；[LineIndex] 作为全文 UTF-16 offset
// 换算的备用能力保留（索引/搜索等后续里程碑会用到）。`core` 为 pub(crate)，
// 未接入的部分会触发 dead_code，故整模块暂豁免。
#![allow(dead_code)]

/// 一个文本位置：0-based 行 + UTF-16 列（从该行起始算）。
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct TextPos {
    pub line: u32,
    pub col: u32,
}

impl TextPos {
    pub const fn new(line: u32, col: u32) -> Self {
        Self { line, col }
    }
}

/// 一个半开区间 `[start, end)`，坐标已保证 `start <= end` 由使用方维护。
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct TextRange {
    pub start: TextPos,
    pub end: TextPos,
}

impl TextRange {
    pub const fn new(start: TextPos, end: TextPos) -> Self {
        Self { start, end }
    }

    pub fn is_empty(&self) -> bool {
        self.start == self.end
    }
}

/// 文档的行索引：记录每行内容（不含行尾终止符）在 UTF-16 空间里的 `[start, end)`。
///
/// 行终止符支持 `\n`、`\r\n`、单个 `\r`（旧 Mac 风格）。文档若以终止符结尾，
/// 末尾计为一个空行（编辑器惯例：`"x\n"` 有 2 行，第 2 行为空）。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LineIndex {
    /// 每行起始的 UTF-16 offset，`starts[0] == 0`；长度 == 行数。
    starts: Vec<u32>,
    /// 每行内容结束（不含终止符）的 UTF-16 offset；长度 == 行数。
    ends: Vec<u32>,
    /// 整个文档的 UTF-16 长度。
    len_utf16: u32,
}

impl LineIndex {
    /// 从文本快照构建行索引。
    pub fn from_str(text: &str) -> Self {
        let mut starts: Vec<u32> = vec![0];
        let mut ends: Vec<u32> = Vec::new();
        let mut utf16: u32 = 0;
        let mut it = text.char_indices().peekable();
        while let Some((_, ch)) = it.next() {
            let before = utf16;
            utf16 += ch.len_utf16() as u32;
            match ch {
                '\n' => {
                    ends.push(before);
                    starts.push(utf16);
                }
                '\r' => {
                    // 把紧随其后的 \n 归入同一终止符。
                    if let Some((_, '\n')) = it.peek() {
                        it.next();
                        utf16 += 1;
                    }
                    ends.push(before);
                    starts.push(utf16);
                }
                _ => {}
            }
        }
        // 最后一行（其后无终止符）内容结束于文档末尾。
        ends.push(utf16);
        Self {
            starts,
            ends,
            len_utf16: utf16,
        }
    }

    /// 行数（>= 1，空文档算 1 行空行）。
    pub fn line_count(&self) -> u32 {
        self.starts.len() as u32
    }

    /// 文档总 UTF-16 长度。
    pub fn len_utf16(&self) -> u32 {
        self.len_utf16
    }

    /// 第 `line` 行内容长度（UTF-16，不含终止符）；行越界返回 None。
    pub fn line_len_utf16(&self, line: u32) -> Option<u32> {
        let i = line as usize;
        if i < self.starts.len() {
            Some(self.ends[i] - self.starts[i])
        } else {
            None
        }
    }

    /// (line,col) → 全局 UTF-16 offset。列会被夹到该行内容末尾；行越界返回 None。
    pub fn pos_to_utf16(&self, pos: TextPos) -> Option<u32> {
        let i = pos.line as usize;
        if i >= self.starts.len() {
            return None;
        }
        let line_start = self.starts[i];
        let line_end = self.ends[i];
        let col = pos.col.min(line_end - line_start);
        Some(line_start + col)
    }

    /// 全局 UTF-16 offset → (line,col)。落在终止符内时夹到该行内容末尾；
    /// `offset > len_utf16` 时按文档末尾处理（不 panic）。
    pub fn utf16_to_pos(&self, offset: u32) -> TextPos {
        let off = offset.min(self.len_utf16);
        // 找到最大的 line 使 starts[line] <= off。
        let line = self.starts.partition_point(|&s| s <= off).saturating_sub(1);
        let line_start = self.starts[line];
        let line_end = self.ends[line];
        let col = if off > line_end {
            line_end - line_start
        } else {
            off - line_start
        };
        TextPos {
            line: line as u32,
            col,
        }
    }

    /// 把坐标夹进文档合法范围，便于外部传入脏值时安全使用。
    pub fn clamp(&self, pos: TextPos) -> TextPos {
        let line = pos.line.min(self.line_count().saturating_sub(1));
        let col = pos.col.min(self.line_len_utf16(line).unwrap_or(0));
        TextPos { line, col }
    }
}

/// 把某行内的 **UTF-16 列** 转成该行内的 **char 偏移**（对接 ropey 的 char 索引）。
///
/// 若列落在代理对（非 BMP 码点）中间，向前夹到该码点起始，保证不拆分码点。
/// 列超过行实际长度时返回整行 char 数（调用方应先按行长夹取）。
pub fn utf16_col_to_char(line: &str, col_utf16: u32) -> usize {
    let mut utf16 = 0u32;
    let mut chars = 0usize;
    for ch in line.chars() {
        if utf16 >= col_utf16 {
            break;
        }
        let w = ch.len_utf16() as u32;
        if utf16 + w > col_utf16 {
            break; // 落在代理对中间，停在前一个码点边界
        }
        utf16 += w;
        chars += 1;
    }
    chars
}

/// 把某行内的 **char 偏移** 转成 **UTF-16 列**。`char_idx` 超过行长时返回整行列数。
pub fn char_to_utf16_col(line: &str, char_idx: usize) -> u32 {
    line.chars()
        .take(char_idx)
        .map(|c| c.len_utf16() as u32)
        .sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ascii_two_lines() {
        let idx = LineIndex::from_str("abc\ndef");
        assert_eq!(idx.line_count(), 2);
        assert_eq!(idx.line_len_utf16(0), Some(3));
        assert_eq!(idx.line_len_utf16(1), Some(3));
        assert_eq!(idx.pos_to_utf16(TextPos::new(1, 0)), Some(4)); // 'd'
        assert_eq!(idx.utf16_to_pos(4), TextPos::new(1, 0));
        assert_eq!(idx.utf16_to_pos(6), TextPos::new(1, 2)); // 'f'
    }

    #[test]
    fn trailing_newline_adds_empty_last_line() {
        let idx = LineIndex::from_str("x\n");
        assert_eq!(idx.line_count(), 2);
        assert_eq!(idx.line_len_utf16(1), Some(0));
        assert_eq!(idx.utf16_to_pos(2), TextPos::new(1, 0));
    }

    #[test]
    fn crlf_is_one_terminator() {
        let idx = LineIndex::from_str("a\r\nb");
        assert_eq!(idx.line_count(), 2);
        assert_eq!(idx.line_len_utf16(0), Some(1)); // "a"
        assert_eq!(idx.line_len_utf16(1), Some(1)); // "b"
                                                    // 'b' 的 UTF-16 offset = a(1) + \r\n(2) = 3
        assert_eq!(idx.pos_to_utf16(TextPos::new(1, 0)), Some(3));
        assert_eq!(idx.utf16_to_pos(3), TextPos::new(1, 0));
    }

    #[test]
    fn lone_cr_counts_as_line_break() {
        let idx = LineIndex::from_str("a\rb");
        assert_eq!(idx.line_count(), 2);
        assert_eq!(idx.utf16_to_pos(2), TextPos::new(1, 0));
    }

    #[test]
    fn non_bmp_is_two_utf16_units() {
        // "a😀b": 😀 = 2 UTF-16 code units。
        let idx = LineIndex::from_str("a😀b");
        assert_eq!(idx.line_count(), 1);
        // 整行 UTF-16 长度 = 1 + 2 + 1 = 4
        assert_eq!(idx.line_len_utf16(0), Some(4));
        assert_eq!(idx.len_utf16(), 4);
        // 'b' 的 UTF-16 offset = 3
        assert_eq!(idx.pos_to_utf16(TextPos::new(0, 3)), Some(3));
        assert_eq!(idx.utf16_to_pos(3), TextPos::new(0, 3));
    }

    #[test]
    fn column_is_clamped_to_line_end() {
        let idx = LineIndex::from_str("ab\ncd");
        // 第 0 行只有 2 列，请求 col=9 应夹到行尾。
        assert_eq!(idx.pos_to_utf16(TextPos::new(0, 9)), Some(2));
        let clamped = idx.clamp(TextPos::new(0, 9));
        assert_eq!(clamped, TextPos::new(0, 2));
        // 行越界 clamp 到最后一行。
        assert_eq!(idx.clamp(TextPos::new(99, 99)), TextPos::new(1, 2));
    }

    #[test]
    fn roundtrip_boundaries() {
        let text = "hello\nwörld\n😀\n";
        let idx = LineIndex::from_str(text);
        // 对每个合法行/列边界做 pos→offset→pos 往返。
        for line in 0..idx.line_count() {
            let len = idx.line_len_utf16(line).unwrap();
            for col in 0..=len {
                let pos = TextPos::new(line, col);
                let off = idx.pos_to_utf16(pos).unwrap();
                let back = idx.utf16_to_pos(off);
                assert_eq!(back, pos, "roundtrip failed for {pos:?} (off={off})");
            }
        }
    }

    #[test]
    fn empty_document_has_one_line() {
        let idx = LineIndex::from_str("");
        assert_eq!(idx.line_count(), 1);
        assert_eq!(idx.len_utf16(), 0);
        assert_eq!(idx.line_len_utf16(0), Some(0));
        assert_eq!(idx.utf16_to_pos(0), TextPos::new(0, 0));
        assert_eq!(idx.pos_to_utf16(TextPos::new(0, 0)), Some(0));
    }

    #[test]
    fn utf16_col_to_char_bmp() {
        assert_eq!(utf16_col_to_char("hello", 0), 0);
        assert_eq!(utf16_col_to_char("hello", 3), 3);
        assert_eq!(utf16_col_to_char("hello", 5), 5);
        // 超列夹到行尾
        assert_eq!(utf16_col_to_char("hello", 9), 5);
    }

    #[test]
    fn utf16_col_to_char_surrogate_aware() {
        // "a😀b": 😀 占 2 个 UTF-16 单元（列 1、2）。
        assert_eq!(utf16_col_to_char("a😀b", 0), 0);
        assert_eq!(utf16_col_to_char("a😀b", 1), 1); // emoji 前
        assert_eq!(utf16_col_to_char("a😀b", 2), 1); // 落在代理对中间→夹到码点前
        assert_eq!(utf16_col_to_char("a😀b", 3), 2); // emoji 后
        assert_eq!(utf16_col_to_char("a😀b", 4), 3); // 'b' 后
    }

    #[test]
    fn char_to_utf16_col_matches_inverse() {
        assert_eq!(char_to_utf16_col("hello", 3), 3);
        assert_eq!(char_to_utf16_col("a😀b", 2), 3); // a(1)+😀(2)
        assert_eq!(char_to_utf16_col("a😀b", 3), 4);
        // 往返：char 偏移 → utf16 列 → char 偏移 应一致（对齐码点边界）
        for c in 0..=3 {
            let col = char_to_utf16_col("a😀b", c);
            assert_eq!(utf16_col_to_char("a😀b", col), c);
        }
    }
}
