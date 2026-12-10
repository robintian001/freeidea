//! PSI / 语法高亮 FFI 边界。
//!
//! 约定（AGENTS.md）：
//! - 内部 [crate::psi] 类型不透传，跨 FFI 用本模块自定义镜像（`From<crate::psi::…>`）；
//! - 参数走 `BufferId`（i64），避免整份文本跨 FFI 二次拷贝——Rust 侧直接从 buffer 取文本；
//! - 边界一律 `Result<_, String>`；`None` 表示"未识别 / 无着色"，不算错误。

use flutter_rust_bridge::frb;

use crate::buffer;
use crate::psi::{self, HighlightKind as PsiKind, HighlightSpan as PsiSpan, LanguageId};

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

/// 一段高亮区间（字节偏移，`[start, end)`）。
///
/// 起点/终点是 buffer 文本的 UTF-8 字节索引，Dart 侧上色时按每行长度换算成
/// re_editor 需要的 (line,col)。列表按 start 升序、同起点按 end 升序，窄区间
/// 排在后——按序上色时后者覆盖前者，实现"函数名 > identifier"等优先级。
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

/// 对已打开的 buffer 产高亮 span 列表。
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
    let spans = psi::highlight(lang, &text).map_err(|e| e.to_string())?;
    Ok(spans.into_iter().map(HighlightSpan::from).collect())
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
}
