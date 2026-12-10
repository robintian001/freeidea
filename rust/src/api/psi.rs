//! PSI / 语法高亮 FFI 边界。
//!
//! 约定（AGENTS.md）：
//! - 内部 [crate::psi] 类型不透传，跨 FFI 用本模块自定义镜像（`From<crate::psi::…>`）；
//! - 参数走 `BufferId`（i64），避免整份文本跨 FFI 二次拷贝——Rust 侧直接从 buffer 取文本；
//! - 边界一律 `Result<_, String>`；`None` 表示"未识别 / 无着色"，不算错误。

use flutter_rust_bridge::frb;

use crate::buffer;
use crate::psi::{
    self, HighlightKind as PsiKind, HighlightSpan as PsiSpan, LanguageId, Symbol as PsiSymbol,
    SymbolKind as PsiSymbolKind,
};

/// 语法元素类别；Dart 侧按此映射到 IdePalette 色系。
///
/// 与 [crate::psi::HighlightKind] 一一对应，仅为 frb 镜像而存在。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HighlightKind {
    Comment,
    String,
    Number,
    Keyword,
    Type,
    Function,
    Variable,
    Constant,
    Operator,
    Punctuation,
}

impl From<PsiKind> for HighlightKind {
    fn from(k: PsiKind) -> Self {
        match k {
            PsiKind::Comment => Self::Comment,
            PsiKind::String => Self::String,
            PsiKind::Number => Self::Number,
            PsiKind::Keyword => Self::Keyword,
            PsiKind::Type => Self::Type,
            PsiKind::Function => Self::Function,
            PsiKind::Variable => Self::Variable,
            PsiKind::Constant => Self::Constant,
            PsiKind::Operator => Self::Operator,
            PsiKind::Punctuation => Self::Punctuation,
        }
    }
}

/// 一段高亮区间（UTF-16 code unit 偏移，`[start, end)`）。
///
/// 边界层已把 [crate::psi] 的 UTF-8 byte 偏移换算成 UTF-16 code unit 偏移——
/// 与 Dart `String.length` / `substring` 索引一致，Dart 侧按每行 utf16 起点切片
/// 就能直接喂给 re_editor 的 `spanBuilder`。列表按 start 升序、同起点按 end 升序，
/// 窄区间排在后；上色时后者覆盖前者，实现"函数名 > identifier"等优先级。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HighlightSpan {
    pub start: u32,
    pub end: u32,
    pub kind: HighlightKind,
}

impl From<PsiSpan> for HighlightSpan {
    fn from(s: PsiSpan) -> Self {
        Self {
            start: s.start,
            end: s.end,
            kind: HighlightKind::from(s.kind),
        }
    }
}

/// 对已打开的 buffer 产高亮 span 列表（UTF-16 code unit 偏移）。
///
/// 语言由 buffer 关联的文件扩展名推断；不支持的扩展名返回 `Ok(vec![])`
/// （不是错误——Dart 侧看到空列表就不着色）。buffer 不存在 / 读文本失败时返回 Err。
#[frb(sync)]
pub fn highlight_buffer(buffer_id: i64) -> Result<Vec<HighlightSpan>, String> {
    let text = buffer::get_text(buffer_id).map_err(|e| e.to_string())?;
    let path = buffer::path_of(buffer_id).map_err(|e| e.to_string())?;
    let ext = std::path::Path::new(&path)
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("");
    let Some(lang) = LanguageId::from_extension(ext) else {
        return Ok(Vec::new());
    };
    let raw = psi::highlight(lang, &text).map_err(|e| e.to_string())?;
    // byte → utf16 换算：ASCII 直通，非 ASCII 走 char_indices 表 + 二分。
    Ok(convert_spans_to_utf16(&text, raw))
}

/// 把 tree-sitter 的 byte 偏移 span 换算成 UTF-16 code unit 偏移。
///
/// ASCII 快路径零成本；含多字节字符时按 char 边界建有序表，span 端点二分查表；
/// 若端点落在 char 中间（tree-sitter 不应产生，但兜底防越界），回退到前一个边界。
fn convert_spans_to_utf16(text: &str, raw: Vec<PsiSpan>) -> Vec<HighlightSpan> {
    if text.is_ascii() {
        return raw.into_iter().map(HighlightSpan::from).collect();
    }
    let mut map: Vec<(u32, u32)> = Vec::with_capacity(text.chars().count() + 1);
    let mut utf16_pos: u32 = 0;
    for (byte_pos, ch) in text.char_indices() {
        map.push((byte_pos as u32, utf16_pos));
        utf16_pos += ch.len_utf16() as u32;
    }
    map.push((text.len() as u32, utf16_pos));
    let lookup = |byte: u32| -> u32 {
        match map.binary_search_by_key(&byte, |&(b, _)| b) {
            Ok(i) => map[i].1,
            Err(0) => 0,
            Err(i) => map[i - 1].1,
        }
    };
    raw.into_iter()
        .map(|s| HighlightSpan {
            start: lookup(s.start),
            end: lookup(s.end),
            kind: HighlightKind::from(s.kind),
        })
        .collect()
}

/// 扩展名 → 语言标识（小写串，如 "rust"/"dart"）；未识别返回 `None`。
///
/// Dart 侧在还不知道 buffer（例如新建文件预览）时用它决定要不要走高亮。
#[frb(sync)]
pub fn detect_language(extension: String) -> Option<String> {
    LanguageId::from_extension(&extension).map(|l| match l {
        LanguageId::Rust => "rust".to_string(),
        LanguageId::Dart => "dart".to_string(),
    })
}

/// 符号类别；Structure 面板 / 面包屑按此选图标与分组。
///
/// 与 [crate::psi::SymbolKind] 一一对应，仅为 frb 镜像而存在。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SymbolKind {
    Function,
    Method,
    Struct,
    Enum,
    Trait,
    Field,
    Constant,
    Namespace,
}

impl From<PsiSymbolKind> for SymbolKind {
    fn from(k: PsiSymbolKind) -> Self {
        match k {
            PsiSymbolKind::Function => Self::Function,
            PsiSymbolKind::Method => Self::Method,
            PsiSymbolKind::Struct => Self::Struct,
            PsiSymbolKind::Enum => Self::Enum,
            PsiSymbolKind::Trait => Self::Trait,
            PsiSymbolKind::Field => Self::Field,
            PsiSymbolKind::Constant => Self::Constant,
            PsiSymbolKind::Namespace => Self::Namespace,
        }
    }
}

/// 一个符号定义（Structure 面板的一行）。
///
/// `line` 为 0-based 起始行（Dart 侧跳行时 `+0` 直接喂 re_editor 的
/// `CodeLineSelection.collapsed(index: line, ...)`）。`container` 为所属容器名（
/// 方法 → class/impl 名），顶层为 `None`。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Symbol {
    pub name: String,
    pub kind: SymbolKind,
    pub line: u32,
    pub container: Option<String>,
}

impl From<PsiSymbol> for Symbol {
    fn from(s: PsiSymbol) -> Self {
        Self {
            name: s.name,
            kind: SymbolKind::from(s.kind),
            line: s.line,
            container: s.container,
        }
    }
}

/// 对已打开的 buffer 产符号定义列表（行升序）。
///
/// 语言由 buffer 关联的扩展名推断；不支持的扩展名返回 `Ok(vec![])`。buffer 不存在 /
/// 读文本失败时返回 Err。
#[frb(sync)]
pub fn find_symbols(buffer_id: i64) -> Result<Vec<Symbol>, String> {
    let text = buffer::get_text(buffer_id).map_err(|e| e.to_string())?;
    let path = buffer::path_of(buffer_id).map_err(|e| e.to_string())?;
    let ext = std::path::Path::new(&path)
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("");
    let Some(lang) = LanguageId::from_extension(ext) else {
        return Ok(Vec::new());
    };
    let raw = psi::symbols(lang, &text).map_err(|e| e.to_string())?;
    Ok(raw.into_iter().map(Symbol::from).collect())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    fn write_fixture(tmp: &TempDir, name: &str, content: &str) -> String {
        let path = tmp.path().join(name);
        std::fs::write(&path, content).unwrap();
        path.to_string_lossy().into_owned()
    }

    #[test]
    fn detect_language_maps_known_exts() {
        assert_eq!(detect_language("rs".into()).as_deref(), Some("rust"));
        assert_eq!(detect_language("dart".into()).as_deref(), Some("dart"));
        assert_eq!(detect_language("py".into()), None);
        assert_eq!(detect_language("".into()), None);
    }

    #[test]
    fn highlight_buffer_rust_produces_keyword_and_string() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "a.rs", "fn main() { let s = \"hi\"; }");
        let id = buffer::open(&path).unwrap();
        let spans = highlight_buffer(id).unwrap();
        let kinds: Vec<HighlightKind> = spans.iter().map(|s| s.kind).collect();
        assert!(
            kinds.contains(&HighlightKind::Keyword),
            "rust missing Keyword: {kinds:?}"
        );
        assert!(
            kinds.contains(&HighlightKind::String),
            "rust missing String: {kinds:?}"
        );
        buffer::close(id);
    }

    #[test]
    fn highlight_buffer_dart_produces_keyword_and_number() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "b.dart", "void main() { var n = 42; }");
        let id = buffer::open(&path).unwrap();
        let spans = highlight_buffer(id).unwrap();
        let kinds: Vec<HighlightKind> = spans.iter().map(|s| s.kind).collect();
        assert!(
            kinds.contains(&HighlightKind::Keyword),
            "dart missing Keyword: {kinds:?}"
        );
        assert!(
            kinds.contains(&HighlightKind::Number),
            "dart missing Number: {kinds:?}"
        );
        buffer::close(id);
    }

    #[test]
    fn highlight_buffer_unknown_extension_returns_empty() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "c.txt", "hello world");
        let id = buffer::open(&path).unwrap();
        let spans = highlight_buffer(id).unwrap();
        assert!(spans.is_empty(), "unknown ext should yield no spans");
        buffer::close(id);
    }

    #[test]
    fn highlight_buffer_missing_id_errors() {
        assert!(highlight_buffer(999_999).is_err());
    }

    /// 验收 UTF-16 换算：多字节中文 string literal 的 span 在 Dart `String` 索引下
    /// 仍能 `substring` 拿到完整的 `"中文"`（而非因 UTF-8 byte 长度而拉长到分号后）。
    #[test]
    fn highlight_buffer_returns_utf16_offsets() {
        let tmp = TempDir::new().unwrap();
        let code = "fn main() { let s = \"中文\"; }";
        let path = write_fixture(&tmp, "u.rs", code);
        let id = buffer::open(&path).unwrap();
        let spans = highlight_buffer(id).unwrap();
        let s = spans
            .iter()
            .find(|x| x.kind == HighlightKind::String)
            .expect("string span");
        let utf16: Vec<u16> = code.encode_utf16().collect();
        let got = String::from_utf16(&utf16[(s.start as usize)..(s.end as usize)]).unwrap();
        assert_eq!(got, "\"中文\"", "utf16 slicing mismatch: {s:?}");
        buffer::close(id);
    }

    #[test]
    fn find_symbols_rust_lists_defs() {
        let tmp = TempDir::new().unwrap();
        let code = "struct Config {\n  port: u16,\n}\nimpl Config {\n  fn new() -> Self { todo!() }\n}\nfn main() {}";
        let path = write_fixture(&tmp, "s.rs", code);
        let id = buffer::open(&path).unwrap();
        let syms = find_symbols(id).unwrap();
        let names: Vec<&str> = syms.iter().map(|s| s.name.as_str()).collect();
        assert!(names.contains(&"Config"), "missing struct: {names:?}");
        assert!(names.contains(&"main"), "missing fn: {names:?}");
        let new = syms.iter().find(|s| s.name == "new").expect("new method");
        assert_eq!(new.kind, SymbolKind::Method);
        assert_eq!(new.container.as_deref(), Some("Config"));
        assert_eq!(new.line, 4);
        buffer::close(id);
    }

    #[test]
    fn find_symbols_unknown_extension_returns_empty() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "s.txt", "just text");
        let id = buffer::open(&path).unwrap();
        assert!(find_symbols(id).unwrap().is_empty());
        buffer::close(id);
    }

    #[test]
    fn find_symbols_missing_id_errors() {
        assert!(find_symbols(999_999).is_err());
    }
}
