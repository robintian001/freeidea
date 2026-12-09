//! 版本控制抽象层（M6 起实现）。
//!
//! 计划承载：
//! - 首选 git 后端，基于 `git2` crate
//! - VcsProvider trait 允许未来接入其它 VCS
//! - 状态、diff、log、stash、branch 操作
