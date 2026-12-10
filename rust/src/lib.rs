pub mod api;
mod frb_generated;

// 内部模块（不通过 frb 暴露给 Dart 侧）
pub(crate) mod buffer;
pub(crate) mod core;
pub(crate) mod index;
pub(crate) mod lang;
pub(crate) mod plugin;
pub(crate) mod psi;
pub(crate) mod run;
pub(crate) mod terminal;
pub(crate) mod vcs;
