//! PSI（Program Structure Interface）语法树（M4 起实现）。
//!
//! 计划承载：
//! - tree-sitter 解析器封装（Rust `tree-sitter` crate + 各语言 grammar 子模块）
//! - 增量重解析、节点区间缓存
//! - 供语法高亮 layer 与后续跨文件重构使用
