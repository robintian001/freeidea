//! 集成终端（M3 起实现）。
//!
//! 计划承载：
//! - `portable-pty` 拉起 shell
//! - PTY 字节流通过 frb Stream 回抛到 Dart 侧 xterm.dart
//! - 会话生命周期、resize、退出码
