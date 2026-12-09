//! 文本缓冲内核（M2 起填充实现）。
//!
//! 计划承载：
//! - 基于 `ropey` 的 rope 文本模型
//! - EditOp / UndoStack 事务
//! - BufferHandle 生命周期管理（`buffer_open` / `buffer_close`）
//! - 通过 `flutter_rust_bridge::StreamSink` 向前端推送 `BufferEvent`
//!
//! 参见架构文档 `## 关键契约（FFI 边界）` 一节。
