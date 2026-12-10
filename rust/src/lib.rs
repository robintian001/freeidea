pub mod api;
mod frb_generated;

// 内部模块（不通过 frb 暴露给 Dart 侧）
pub(crate) mod buffer;
pub(crate) mod core;
pub(crate) mod index;
pub(crate) mod lang;
pub(crate) mod plugin;
#[allow(dead_code)] // M4 PSI 地基：api/psi.rs（下一步）才消费，先建后用。
pub(crate) mod psi;
pub(crate) mod run;
pub(crate) mod terminal;
pub(crate) mod vcs;
