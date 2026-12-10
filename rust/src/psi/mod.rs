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
use tree_sitter::{Language, Node, Parser, Query, QueryCursor};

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

/// 符号类别（Structure 面板 / 面包屑用）。比 [HighlightKind] 粗，只区分可跳转的
/// 定义种类。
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

/// 一个符号定义（Structure 面板的一行）。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Symbol {
    pub name: String,
    pub kind: SymbolKind,
    /// 定义起始行（0-based），跳行时用。
    pub line: u32,
    /// 所属容器名（方法 → impl/class 名；字段 → struct/class 名）；顶层为 `None`。
    pub container: Option<String>,
}

/// 解析 `code` 并产出符号定义列表（按出现顺序，行升序）。
///
/// 采用「递归下降 + 节点类型表」而非 Query：符号种类少、跨语言节点名差异靠一张
/// 匹配表即可覆盖，且容器（方法归属）需沿祖先传递，树遍历比多 pattern 更直观。
pub fn symbols(lang: LanguageId, code: &str) -> Result<Vec<Symbol>, IdeError> {
    let grammar = lang.grammar();
    let mut parser = Parser::new();
    parser
        .set_language(&grammar)
        .map_err(|e| IdeError::wrap("psi.symbols.set_language", e))?;
    let tree = parser
        .parse(code, None)
        .ok_or_else(|| IdeError::Other("psi.symbols: parse returned no tree".into()))?;
    let mut out = Vec::new();
    walk_symbols(tree.root_node(), lang, code, None, &mut out);
    out.sort_by_key(|s| s.line);
    Ok(out)
}

/// 深度优先遍历：命中定义节点则产 [Symbol]，并把容器名向下传递。
fn walk_symbols(
    node: Node,
    lang: LanguageId,
    src: &str,
    container: Option<&str>,
    out: &mut Vec<Symbol>,
) {
    let count = node.child_count();
    for i in 0..count {
        let Some(child) = node.child(i as u32) else {
            continue;
        };
        let kind = child.kind();
        // impl 块：不产自身符号，但以其类型名作为容器的子级作用域。
        if kind == "impl_item" {
            let impl_name = child
                .child_by_field_name("type")
                .and_then(|t| text_of(t, src))
                .unwrap_or_else(|| "impl".to_string());
            walk_symbols(child, lang, src, Some(&impl_name), out);
            continue;
        }
        if let Some(sym_kind) = classify_symbol(lang, kind) {
            let name = extract_name(child, src).unwrap_or_else(|| "<anonymous>".to_string());
            // 函数若落在类型容器内 → 视作方法。
            let effective = match (sym_kind, container) {
                (SymbolKind::Function, Some(_)) => SymbolKind::Method,
                (k, _) => k,
            };
            out.push(Symbol {
                name: name.clone(),
                kind: effective,
                line: child.start_position().row as u32,
                container: container.map(str::to_string),
            });
            // 类型/命名空间节点是容器：其内部定义归属到该名字下。
            if is_container_kind(kind) {
                walk_symbols(child, lang, src, Some(&name), out);
            } else {
                walk_symbols(child, lang, src, container, out);
            }
        } else {
            // 非定义节点：保持当前容器继续下探（函数体、字段列表等）。
            walk_symbols(child, lang, src, container, out);
        }
    }
}

/// 节点类型 → 符号种类（按语言）。未覆盖的返回 `None`（继续下探）。
fn classify_symbol(lang: LanguageId, kind: &str) -> Option<SymbolKind> {
    use SymbolKind::*;
    Some(match (lang, kind) {
        (LanguageId::Rust, "function_item") => Function,
        (LanguageId::Rust, "function_signature_item") => Method,
        (LanguageId::Rust, "struct_item") => Struct,
        (LanguageId::Rust, "enum_item") => Enum,
        (LanguageId::Rust, "trait_item") => Trait,
        (LanguageId::Rust, "const_item") | (LanguageId::Rust, "static_item") => Constant,
        (LanguageId::Rust, "field_declaration") => Field,
        (LanguageId::Rust, "mod_item") | (LanguageId::Rust, "module_item") => Namespace,
        (LanguageId::Dart, "function_declaration") => Function,
        (LanguageId::Dart, "method_declaration") => Method,
        (LanguageId::Dart, "class_declaration")
        | (LanguageId::Dart, "abstract_class_declaration")
        | (LanguageId::Dart, "mixin_declaration")
        | (LanguageId::Dart, "extension_declaration") => Struct,
        (LanguageId::Dart, "enum_declaration") => Enum,
        (LanguageId::Dart, "field_declaration") => Field,
        (LanguageId::Dart, "top_level_variable_declaration") => Constant,
        _ => return None,
    })
}

/// 该定义节点是否会作为其它符号的容器（类型 / 命名空间）。
fn is_container_kind(kind: &str) -> bool {
    matches!(
        kind,
        "struct_item"
            | "enum_item"
            | "trait_item"
            | "mod_item"
            | "module_item"
            | "class_declaration"
            | "abstract_class_declaration"
            | "enum_declaration"
            | "mixin_declaration"
            | "extension_declaration"
    )
}

/// 提取定义名：优先 `name` 字段（含签名子节点），否则取最浅的 identifier 类子节点。
fn extract_name(node: Node, src: &str) -> Option<String> {
    if let Some(n) = find_name_field(node, src) {
        return Some(n);
    }
    first_identifier(node, src)
}

/// 递归找 `name` 字段（先序，签名在 body 之前，故先命中定义名）。
fn find_name_field(node: Node, src: &str) -> Option<String> {
    if let Some(n) = node.child_by_field_name("name") {
        if n.is_named() {
            if let Some(t) = text_of(n, src) {
                return Some(t);
            }
        }
    }
    for i in 0..node.child_count() {
        if let Some(c) = node.child(i as u32) {
            if let Some(t) = find_name_field(c, src) {
                return Some(t);
            }
        }
    }
    None
}

/// 广度优先取最浅的 identifier / type_identifier / field_identifier 文本。
fn first_identifier(node: Node, src: &str) -> Option<String> {
    let mut queue = std::collections::VecDeque::new();
    queue.push_back(node);
    while let Some(n) = queue.pop_front() {
        if matches!(
            n.kind(),
            "identifier" | "type_identifier" | "field_identifier"
        ) {
            if let Some(t) = text_of(n, src) {
                return Some(t);
            }
        }
        for i in 0..n.child_count() {
            if let Some(c) = n.child(i as u32) {
                queue.push_back(c);
            }
        }
    }
    None
}

fn text_of(node: Node, src: &str) -> Option<String> {
    node.utf8_text(src.as_bytes()).ok().map(|s| s.to_string())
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

    fn syms(lang: LanguageId, code: &str) -> Vec<Symbol> {
        symbols(lang, code).expect("symbols ok")
    }

    #[test]
    fn rust_symbols_captures_defs_and_line_numbers() {
        let code = "pub struct Config {\n  port: u16,\n}\nimpl Config {\n  pub fn new() -> Self { Self { port: 0 } }\n}\nfn main() {}\nconst VERSION: &str = \"1\";";
        let got = syms(LanguageId::Rust, code);
        let find = |n: &str| got.iter().find(|s| s.name == n);
        // struct 在 L0，字段 port 在 L1 且容器为 Config。
        let cfg = find("Config").expect("Config");
        assert_eq!(cfg.kind, SymbolKind::Struct);
        assert_eq!(cfg.line, 0);
        let port = find("port").expect("port field");
        assert_eq!(port.kind, SymbolKind::Field);
        assert_eq!(port.line, 1);
        assert_eq!(port.container.as_deref(), Some("Config"));
        // impl 里的 new → Method，容器 = Config，行 L4。
        let new = find("new").expect("new method");
        assert_eq!(new.kind, SymbolKind::Method);
        assert_eq!(new.container.as_deref(), Some("Config"));
        assert_eq!(new.line, 4);
        // 顶层 main → Function，无容器。
        let main = find("main").expect("main fn");
        assert_eq!(main.kind, SymbolKind::Function);
        assert_eq!(main.container, None);
        assert_eq!(main.line, 6);
        let ver = find("VERSION").expect("const");
        assert_eq!(ver.kind, SymbolKind::Constant);
        assert_eq!(ver.line, 7);
    }

    #[test]
    fn rust_symbols_sorted_by_line() {
        let code = "fn a() {}\nstruct S;\nfn b() {}";
        let got = syms(LanguageId::Rust, code);
        let lines: Vec<u32> = got.iter().map(|s| s.line).collect();
        let mut sorted = lines.clone();
        sorted.sort();
        assert_eq!(lines, sorted, "symbols must be line-sorted: {got:?}");
    }

    #[test]
    fn dart_symbols_captures_class_method_field() {
        let code =
            "class Foo {\n  int bar = 1;\n  void baz() {}\n}\nvoid top() {}\nenum E { a, b }";
        let got = syms(LanguageId::Dart, code);
        let find = |n: &str| got.iter().find(|s| s.name == n);
        let foo = find("Foo").expect("Foo class");
        assert_eq!(foo.kind, SymbolKind::Struct);
        assert_eq!(foo.line, 0);
        let baz = find("baz").expect("baz method");
        assert_eq!(baz.kind, SymbolKind::Method);
        assert_eq!(baz.container.as_deref(), Some("Foo"));
        assert_eq!(baz.line, 2);
        let top = find("top").expect("top fn");
        assert_eq!(top.kind, SymbolKind::Function);
        assert_eq!(top.container, None);
        assert_eq!(top.line, 4);
        let e = find("E").expect("enum E");
        assert_eq!(e.kind, SymbolKind::Enum);
        assert_eq!(e.line, 5);
    }

    #[test]
    fn symbols_empty_for_unsupported_content() {
        // 空内容 / 无定义 → 空列表，不报错。
        assert!(symbols(LanguageId::Rust, "").unwrap().is_empty());
        assert!(syms(LanguageId::Dart, "// only a comment").is_empty());
    }
}
