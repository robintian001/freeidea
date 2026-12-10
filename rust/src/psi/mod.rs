//! PSI（Program Structure Interface）语法树与语法高亮 span 产出（M4 起实现）。
//!
//! 职责（语言无关的地基层）：
//! - [LanguageId]：扩展名 → 语言；持 tree-sitter grammar 句柄。
//! - [highlight]：解析源码，用每语言的 highlights query 把 capture 名映射为
//!   [HighlightKind]，产出按字节区间排序的 [HighlightSpan] 列表。
//!
//! 设计约束：FFI 边界（api/psi.rs）仍以 `Result<_, String>` 收口，本模块内部用
//! [IdeError]。span 用 byte 偏移（与 tree-sitter 原生一致），Dart 侧上色时再按
//! 每行文本换算成 (line,col)。

use streaming_iterator::StreamingIterator;
use tree_sitter::{Language, Parser, Query, QueryCursor};

use crate::core::error::IdeError;

/// 受支持的语言。M4 起步只接 Rust / Dart，后续按 grammar 可用性扩展。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LanguageId {
    Rust,
    Dart,
}

impl LanguageId {
    /// 按文件扩展名（不含点）映射语言；未知返回 `None`。
    pub fn from_extension(ext: &str) -> Option<Self> {
        match ext.to_ascii_lowercase().as_str() {
            "rs" => Some(Self::Rust),
            "dart" => Some(Self::Dart),
            _ => None,
        }
    }

    /// 返回该语言的 tree-sitter grammar 句柄。
    pub fn grammar(self) -> Language {
        match self {
            Self::Rust => tree_sitter_rust::LANGUAGE.into(),
            Self::Dart => tree_sitter_dart::LANGUAGE.into(),
        }
    }

    /// 该语言的高亮 query（capture 名 → [HighlightKind]）。
    fn highlights_query(self) -> &'static str {
        match self {
            Self::Rust => RUST_HIGHLIGHTS,
            Self::Dart => DART_HIGHLIGHTS,
        }
    }
}

/// 语法元素类别。Dart 侧按此映射到 [crate] 的 IdePalette 色系。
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

impl HighlightKind {
    /// 从 query capture 名映射；未知 capture 返回 `None`（跳过，不着色）。
    fn from_capture(name: &str) -> Option<Self> {
        Some(match name {
            "comment" => Self::Comment,
            "string" => Self::String,
            "number" => Self::Number,
            "keyword" => Self::Keyword,
            "type" => Self::Type,
            "function" => Self::Function,
            "variable" => Self::Variable,
            "constant" => Self::Constant,
            "operator" => Self::Operator,
            "punctuation" => Self::Punctuation,
            _ => return None,
        })
    }
}

/// 一段高亮区间（字节偏移，`[start, end)`）。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HighlightSpan {
    pub start: u32,
    pub end: u32,
    pub kind: HighlightKind,
}

/// 解析 `code` 并产出高亮 span 列表。
///
/// 结果按 `start` 升序、同起点按 `end` 升序（更窄的区间排在后），Dart 侧按序上色
/// 时后者覆盖前者，从而窄规则（如函数名）优先于宽规则（如 identifier→variable）。
pub fn highlight(lang: LanguageId, code: &str) -> Result<Vec<HighlightSpan>, IdeError> {
    let grammar = lang.grammar();
    let mut parser = Parser::new();
    parser
        .set_language(&grammar)
        .map_err(|e| IdeError::wrap("psi.set_language", e))?;
    let tree = parser
        .parse(code, None)
        .ok_or_else(|| IdeError::Other("psi: parse returned no tree".into()))?;

    let query = Query::new(&grammar, lang.highlights_query())
        .map_err(|e| IdeError::wrap("psi.query", e))?;

    let mut cursor = QueryCursor::new();
    let mut matches = cursor.matches(&query, tree.root_node(), code.as_bytes());
    let mut spans = Vec::new();
    while let Some(mat) = matches.next() {
        for cap in mat.captures {
            let name = query.capture_names()[cap.index as usize];
            let Some(kind) = HighlightKind::from_capture(name) else {
                continue;
            };
            spans.push(HighlightSpan {
                start: cap.node.start_byte() as u32,
                end: cap.node.end_byte() as u32,
                kind,
            });
        }
    }

    spans.sort_by(|a, b| a.start.cmp(&b.start).then(a.end.cmp(&b.end)));
    Ok(spans)
}

/// Rust 高亮 query（capture 名 → HighlightKind）。节点名经 sexp dump 实测校正。
const RUST_HIGHLIGHTS: &str = r#"
(line_comment) @comment
(block_comment) @comment

(string_literal) @string
(char_literal) @string

(integer_literal) @number
(float_literal) @number
(boolean_literal) @constant

(primitive_type) @type
(type_identifier) @type

(function_item name: (identifier) @function)
(call_expression function: (field_expression field: (field_identifier) @function))
(field_declaration name: (field_identifier) @variable)

[
  "fn" "let" "const" "static" "use" "mod" "struct" "enum" "impl" "trait"
  "type" "for" "while" "loop" "if" "else" "match" "return" "pub"
  "as" "where" "in" "move" "unsafe" "dyn" "async" "await"
] @keyword
"#;

/// Dart 高亮 query。类名是 `class_declaration name:(identifier)`，基本类型走 `type_identifier`。
const DART_HIGHLIGHTS: &str = r#"
(comment) @comment

(string_literal) @string

(decimal_integer_literal) @number
(hex_integer_literal) @number
(decimal_floating_point_literal) @number

(void_type) @type
(type_identifier) @type
(class_declaration name: (identifier) @type)

(function_signature name: (identifier) @function)
(call_expression function: (member_expression property: (identifier) @function))

[
  "class" "abstract" "extends" "implements" "with" "var" "final" "const" "late"
  "if" "else" "for" "while" "do" "return" "import" "library" "part" "export"
  "new" "this" "super" "async" "await" "try" "catch" "finally" "switch" "case"
  "default" "break" "continue" "is" "as" "in" "mixin" "typedef" "enum" "get"
  "set" "required" "external" "covariant"
] @keyword
"#;

#[cfg(test)]
mod tests {
    use super::*;

    fn kinds_of(lang: LanguageId, code: &str) -> Vec<HighlightKind> {
        highlight(lang, code)
            .expect("highlight ok")
            .into_iter()
            .map(|s| s.kind)
            .collect()
    }

    #[test]
    fn extension_mapping() {
        assert_eq!(LanguageId::from_extension("rs"), Some(LanguageId::Rust));
        assert_eq!(LanguageId::from_extension("DART"), Some(LanguageId::Dart));
        assert_eq!(LanguageId::from_extension("py"), None);
    }

    #[test]
    fn parses_both_languages() {
        for (lang, code) in [
            (LanguageId::Rust, "fn main() { let x = 1; }"),
            (LanguageId::Dart, "void main() { var x = 1; }"),
        ] {
            let mut parser = tree_sitter::Parser::new();
            parser
                .set_language(&lang.grammar())
                .unwrap_or_else(|e| panic!("{lang:?} set_language failed: {e}"));
            let tree = parser
                .parse(code, None)
                .unwrap_or_else(|| panic!("{lang:?} parse returned None"));
            assert!(tree.root_node().child_count() > 0, "{lang:?} empty tree");
        }
    }

    /// highlight() 必须对两语言都返回 Ok——query 里若引用了 grammar 不存在的
    /// 节点/token，Query::new 会报错，这里第一时间拦截。
    #[test]
    fn highlight_queries_compile() {
        for lang in [LanguageId::Rust, LanguageId::Dart] {
            let res = highlight(lang, "// hi\nfn_or_void() {}");
            assert!(res.is_ok(), "{lang:?} query failed: {:?}", res.err());
        }
    }

    #[test]
    fn rust_captures_keyword_string_number_comment() {
        let code = "fn main() {\n  // c\n  let s = \"hi\";\n  let n = 42;\n}";
        let kinds = kinds_of(LanguageId::Rust, code);
        for expect in [
            HighlightKind::Keyword,
            HighlightKind::Comment,
            HighlightKind::String,
            HighlightKind::Number,
            HighlightKind::Function,
        ] {
            assert!(
                kinds.contains(&expect),
                "rust missing {expect:?}: {kinds:?}"
            );
        }
    }

    #[test]
    fn dart_captures_keyword_string_number_comment() {
        let code = "void main() {\n  // c\n  var s = 'hi';\n  final n = 42;\n}";
        let kinds = kinds_of(LanguageId::Dart, code);
        for expect in [
            HighlightKind::Keyword,
            HighlightKind::Comment,
            HighlightKind::String,
            HighlightKind::Number,
            HighlightKind::Function,
        ] {
            assert!(
                kinds.contains(&expect),
                "dart missing {expect:?}: {kinds:?}"
            );
        }
    }

    #[test]
    fn spans_are_sorted_and_in_bounds() {
        let code = "fn main() { let s = \"x\"; }";
        let spans = highlight(LanguageId::Rust, code).unwrap();
        let bytes = code.len() as u32;
        for w in spans.windows(2) {
            assert!(
                (w[0].start, w[0].end) <= (w[1].start, w[1].end),
                "not sorted: {w:?}"
            );
        }
        for s in &spans {
            assert!(s.start < s.end && s.end <= bytes, "out of bounds: {s:?}");
        }
    }
}
