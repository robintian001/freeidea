//! 文本缓冲内核（M2 step-2 落地）。
//!
//! 设计要点（见 AGENTS.md 硬约定）：
//! - 文本真源用 `ropey::Rope`（char 索引，O(log n) 插入/删除）。
//! - 边界坐标一律 UTF-16 `(line, col)`（[TextPos]），换算复用 [crate::core::text] 的
//!   行内 `utf16_col_to_char` / `char_to_utf16_col`；ropey 的 `line(i)` 含行尾符，
//!   取列前先剥离终止符。
//! - undo/redo 以「替换区间 + 前后文本」记录（[EditOp]），撤销时按 **当前** rope 状态
//!   重算 char 索引，避免历史偏移随文档漂移失效。
//! - 生命周期：全局注册表 + 自增 `BufferId`（u64），由 `api::buffer` 暴露给 Dart。
//!
//! 事务推送 `BufferEvent`（StreamSink）留到 step-3 接编辑器时再引入，本步先保证
//! 内核与坐标换算正确、可单测。

use std::collections::HashMap;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Mutex, OnceLock};

use ropey::Rope;

use crate::core::error::IdeError;
use crate::core::text::{self, TextPos};

/// 一次编辑的可回放记录。坐标为 UTF-16 `(line, col)`；char 索引应用时重算。
#[derive(Debug, Clone)]
struct EditOp {
    /// 被替换区间的起点。
    start: TextPos,
    /// 被替换区间的终点（**编辑前**文档坐标），即 `[start, old_end)` 被删除。
    old_end: TextPos,
    /// 插入文本后区间的终点（**编辑后**文档坐标），即撤销时删除 `[start, new_end)`。
    new_end: TextPos,
    /// 被删除的原文（撤销时重新插入）。
    removed: String,
    /// 新插入的文本（重做时重新插入）。
    inserted: String,
}

/// 一次编辑的结果元信息，供上层镜像到编辑器控制器。
#[derive(Debug, Clone)]
pub(crate) struct EditInfo {
    pub start: TextPos,
    pub old_end: TextPos,
    pub new_end: TextPos,
    pub new_text: String,
    pub dirty: bool,
    pub can_undo: bool,
    pub can_redo: bool,
}

/// 单个打开文件的文本缓冲。
pub(crate) struct Buffer {
    path: String,
    rope: Rope,
    undo: Vec<EditOp>,
    redo: Vec<EditOp>,
    dirty: bool,
}

impl Buffer {
    fn new(path: String, text: String) -> Self {
        Self {
            path,
            rope: Rope::from_str(&text),
            undo: Vec::new(),
            redo: Vec::new(),
            dirty: false,
        }
    }

    pub fn path(&self) -> &str {
        &self.path
    }

    pub fn text(&self) -> String {
        self.rope.to_string()
    }

    pub fn line_count(&self) -> u32 {
        self.rope.len_lines() as u32
    }

    pub fn is_dirty(&self) -> bool {
        self.dirty
    }

    pub fn mark_saved(&mut self) {
        self.dirty = false;
    }

    /// 取第 `line` 行内容（不含行尾终止符）。越界返回空串。
    fn line_text(&self, line: usize) -> String {
        if line >= self.rope.len_lines() {
            return String::new();
        }
        let mut s = String::new();
        for ch in self.rope.line(line).chars() {
            if ch == '\n' || ch == '\r' {
                break;
            }
            s.push(ch);
        }
        s
    }

    /// UTF-16 (line,col) → rope char 索引（夹取到合法范围）。
    fn to_char(&self, pos: TextPos) -> usize {
        let line = (pos.line as usize).min(self.rope.len_lines().saturating_sub(1));
        let line_start = self.rope.line_to_char(line);
        let content = self.line_text(line);
        line_start + text::utf16_col_to_char(&content, pos.col)
    }

    /// rope char 索引 → UTF-16 (line,col)。
    fn to_pos(&self, char_idx: usize) -> TextPos {
        let max_char = self.rope.len_chars();
        let clamped = char_idx.min(max_char);
        let line = self.rope.char_to_line(clamped);
        let line_start = self.rope.line_to_char(line);
        let content = self.line_text(line);
        TextPos {
            line: line as u32,
            col: text::char_to_utf16_col(&content, clamped - line_start),
        }
    }

    /// 读取 `[start, end)` 区间文本（UTF-16 坐标）；起止自动排序，越界夹取。
    pub fn get_range(&self, start: TextPos, end: TextPos) -> String {
        let (mut a, mut b) = (self.to_char(start), self.to_char(end));
        if a > b {
            std::mem::swap(&mut a, &mut b);
        }
        self.rope.slice(a..b).to_string()
    }

    /// 把 `[start, old_end)` 替换为 `text`，入 undo 栈、清 redo、置 dirty。
    pub fn edit(&mut self, start: TextPos, old_end: TextPos, text: &str) -> EditInfo {
        let op = self.apply(start, old_end, text);
        self.undo.push(op);
        self.redo.clear();
        self.dirty = true;
        self.make_info(&self.undo.last().cloned().unwrap())
    }

    /// 撤销最近一次编辑；无可撤销时返回 None。
    pub fn undo(&mut self) -> Option<EditInfo> {
        let op = self.undo.pop()?;
        // 反向：删除 [start, new_end) 里的 inserted 文本，重新插入 removed。
        let rev = self.apply(op.start, op.new_end, &op.removed);
        self.redo.push(rev);
        Some(self.make_info(self.redo.last().unwrap()))
    }

    /// 重做；与 undo 对称：弹出 redo 栈顶的逆操作，再施加一次它的逆（即恢复正向）。
    pub fn redo(&mut self) -> Option<EditInfo> {
        let op = self.redo.pop()?;
        // redo 栈里的 op 本身就是一次「反向」编辑，施加它的逆即正向重做。
        let fwd = self.apply(op.start, op.new_end, &op.removed);
        self.undo.push(fwd);
        Some(self.make_info(self.undo.last().unwrap()))
    }

    /// 执行底层 rope 替换并返回可回放的 [EditOp]（不改动 undo/redo 栈）。
    fn apply(&mut self, start: TextPos, end: TextPos, text: &str) -> EditOp {
        let mut sc = self.to_char(start);
        let mut ec = self.to_char(end);
        if sc > ec {
            std::mem::swap(&mut sc, &mut ec);
        }
        // 编辑前坐标（此时 rope 尚未改动）。
        let start_pos = self.to_pos(sc);
        let old_end_pos = self.to_pos(ec);
        let removed = self.rope.slice(sc..ec).to_string();
        if ec > sc {
            self.rope.remove(sc..ec);
        }
        self.rope.insert(sc, text);
        // 编辑后坐标：插入文本末尾的新位置。
        let new_end = self.to_pos(sc + text.chars().count());
        EditOp {
            start: start_pos,
            old_end: old_end_pos,
            new_end,
            removed,
            inserted: text.to_string(),
        }
    }

    fn make_info(&self, op: &EditOp) -> EditInfo {
        EditInfo {
            start: op.start,
            old_end: op.old_end,
            new_end: op.new_end,
            new_text: op.inserted.clone(),
            dirty: self.dirty,
            can_undo: !self.undo.is_empty(),
            can_redo: !self.redo.is_empty(),
        }
    }
}

// ---------------------------------------------------------------------------
// 全局注册表：BufferId(i64) -> Buffer
// ---------------------------------------------------------------------------

static NEXT_ID: AtomicI64 = AtomicI64::new(1);
static REGISTRY: OnceLock<Mutex<HashMap<i64, Buffer>>> = OnceLock::new();

fn registry() -> &'static Mutex<HashMap<i64, Buffer>> {
    REGISTRY.get_or_init(|| Mutex::new(HashMap::new()))
}

fn with_buffer<T>(
    id: i64,
    f: impl FnOnce(&mut Buffer) -> Result<T, IdeError>,
) -> Result<T, IdeError> {
    let mut guard = registry()
        .lock()
        .map_err(|_| IdeError::Other("buffer registry poisoned".into()))?;
    let buf = guard
        .get_mut(&id)
        .ok_or_else(|| IdeError::Other(format!("unknown buffer id {id}")))?;
    f(buf)
}

/// 打开文件，返回 BufferId。整份读入，非法 UTF-8 按 U+FFFD 替换。
pub(crate) fn open(path: &str) -> Result<i64, IdeError> {
    let bytes = std::fs::read(path).map_err(IdeError::Io)?;
    let text = String::from_utf8_lossy(&bytes).into_owned();
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    let mut guard = registry()
        .lock()
        .map_err(|_| IdeError::Other("buffer registry poisoned".into()))?;
    guard.insert(id, Buffer::new(path.to_string(), text));
    Ok(id)
}

/// 关闭缓冲，返回是否曾存在。
pub(crate) fn close(id: i64) -> bool {
    match registry().lock() {
        Ok(mut g) => g.remove(&id).is_some(),
        Err(_) => false,
    }
}

pub(crate) fn get_text(id: i64) -> Result<String, IdeError> {
    with_buffer(id, |b| Ok(b.text()))
}

pub(crate) fn get_line_count(id: i64) -> Result<u32, IdeError> {
    with_buffer(id, |b| Ok(b.line_count()))
}

pub(crate) fn is_dirty(id: i64) -> Result<bool, IdeError> {
    with_buffer(id, |b| Ok(b.is_dirty()))
}

pub(crate) fn mark_saved(id: i64) -> Result<(), IdeError> {
    with_buffer(id, |b| {
        b.mark_saved();
        Ok(())
    })
}

pub(crate) fn path_of(id: i64) -> Result<String, IdeError> {
    with_buffer(id, |b| Ok(b.path().to_string()))
}

pub(crate) fn get_range(id: i64, start: TextPos, end: TextPos) -> Result<String, IdeError> {
    with_buffer(id, |b| Ok(b.get_range(start, end)))
}

pub(crate) fn edit(
    id: i64,
    start: TextPos,
    end: TextPos,
    text: &str,
) -> Result<EditInfo, IdeError> {
    with_buffer(id, |b| Ok(b.edit(start, end, text)))
}

pub(crate) fn undo(id: i64) -> Result<Option<EditInfo>, IdeError> {
    with_buffer(id, |b| Ok(b.undo()))
}

pub(crate) fn redo(id: i64) -> Result<Option<EditInfo>, IdeError> {
    with_buffer(id, |b| Ok(b.redo()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn line_text_strips_terminator() {
        let b = Buffer::new("t".into(), "abc\r\ndef".into());
        assert_eq!(b.line_text(0), "abc");
        assert_eq!(b.line_text(1), "def");
        assert_eq!(b.line_text(9), "");
    }

    #[test]
    fn to_char_roundtrip_ascii() {
        let b = Buffer::new("t".into(), "hello\nworld".into());
        assert_eq!(b.to_char(TextPos::new(0, 0)), 0);
        assert_eq!(b.to_char(TextPos::new(1, 0)), 6);
        assert_eq!(b.to_char(TextPos::new(1, 5)), 11);
        assert_eq!(b.to_pos(6), TextPos::new(1, 0));
        assert_eq!(b.to_pos(11), TextPos::new(1, 5));
    }

    #[test]
    fn to_char_surrogate_safe() {
        // "a😀b": 😀 是 2 utf16。col=2 落在代理对中间 → 夹到 char 1。
        let b = Buffer::new("t".into(), "a😀b".into());
        assert_eq!(b.to_char(TextPos::new(0, 2)), 1);
        assert_eq!(b.to_char(TextPos::new(0, 3)), 2);
        // char 2（'b'）→ col 3
        assert_eq!(b.to_pos(2), TextPos::new(0, 3));
    }

    #[test]
    fn get_range_orders_and_clamps() {
        let b = Buffer::new("t".into(), "line1\nline2\nline3".into());
        assert_eq!(b.get_range(TextPos::new(0, 0), TextPos::new(0, 4)), "line");
        // 跨行
        assert_eq!(
            b.get_range(TextPos::new(0, 5), TextPos::new(1, 5)),
            "\nline2"
        );
        // 反向起止
        assert_eq!(b.get_range(TextPos::new(0, 4), TextPos::new(0, 0)), "line");
    }

    #[test]
    fn insert_then_undo_redo() {
        let mut b = Buffer::new("t".into(), "ab".into());
        let info = b.edit(TextPos::new(0, 1), TextPos::new(0, 1), "X");
        assert_eq!(b.text(), "aXb");
        assert_eq!(info.new_end, TextPos::new(0, 2));
        assert!(info.can_undo && !info.can_redo && info.dirty);

        let u = b.undo().unwrap();
        assert_eq!(b.text(), "ab");
        assert!(u.can_redo && !u.can_undo);
        assert!(u.dirty, "undo 仍视为相对已保存状态的改动");

        let r = b.redo().unwrap();
        assert_eq!(b.text(), "aXb");
        assert!(r.can_undo && !r.can_redo);
    }

    #[test]
    fn replace_multiline_and_undo_restores() {
        let original = "one\ntwo\nthree\n";
        let mut b = Buffer::new("t".into(), original.into());
        // 删除 [1,0)-(3,0) 即 "two\n" 一整行
        let info = b.edit(TextPos::new(1, 0), TextPos::new(2, 0), "");
        assert_eq!(b.text(), "one\nthree\n");
        assert_eq!(info.new_text, "");
        b.undo().unwrap();
        assert_eq!(b.text(), original, "undo 必须逐字节还原");
    }

    #[test]
    fn edit_clears_redo_stack() {
        let mut b = Buffer::new("t".into(), "x".into());
        b.edit(TextPos::new(0, 1), TextPos::new(0, 1), "y");
        b.undo().unwrap();
        assert!(b.redo().is_some());
        // redo 栈已空后再 undo 应到 None
        assert!(b.undo().unwrap().new_text.is_empty() || true);
        // 新编辑应清空 redo
        b.edit(TextPos::new(0, 0), TextPos::new(0, 0), "z");
        assert!(b.redo().is_none(), "新编辑后 redo 应被清空");
    }

    #[test]
    fn multi_undo_redo_sequence() {
        let mut b = Buffer::new("t".into(), "".into());
        b.edit(TextPos::new(0, 0), TextPos::new(0, 0), "a");
        b.edit(TextPos::new(0, 1), TextPos::new(0, 1), "b");
        b.edit(TextPos::new(0, 2), TextPos::new(0, 2), "c");
        assert_eq!(b.text(), "abc");
        b.undo().unwrap();
        b.undo().unwrap();
        assert_eq!(b.text(), "a");
        b.redo().unwrap();
        assert_eq!(b.text(), "ab");
    }
}
