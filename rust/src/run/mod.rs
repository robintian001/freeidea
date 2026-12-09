//! 运行 / 调试器（M7 起实现）。
//!
//! 计划承载：
//! - RunConfig 模型（可执行、args、env、cwd）
//! - DAP（Debug Adapter Protocol）客户端
//! - 与 terminal 复用 PTY 输出通道
