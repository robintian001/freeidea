//! 集成终端的 FFI 边界（M3）。
//!
//! 约定（AGENTS.md）：
//! - 边界一律 `Result<T, String>`（`#[frb(sync)]` 用于命令式调用）。
//! - PTY 输出走 frb 的 `StreamSink`：Dart 侧得到一个 `Stream<TerminalChunk>`，
//!   每块是原始字节（`Uint8List`），直接喂给 xterm.dart 渲染。
//! - 大字节不驻留 Rust：reader 线程即时转发，通道仅短暂缓冲。

use flutter_rust_bridge::frb;

use crate::frb_generated::StreamSink;
use crate::terminal;

/// 一段终端输出（PTY 原始 ANSI 字节；Dart 侧 `Uint8List`）。
pub struct TerminalChunk {
    pub bytes: Vec<u8>,
}

/// 起一个 shell 会话，返回会话 id（`shell` 传空串则用 `$SHELL` / `/bin/sh`）。
#[frb(sync)]
pub fn terminal_start(cwd: String, shell: String, rows: u32, cols: u32) -> Result<i64, String> {
    let shell_opt = if shell.is_empty() {
        None
    } else {
        Some(shell.as_str())
    };
    terminal::start(&cwd, shell_opt, rows, cols).map_err(|e| e.to_string())
}

/// 把键盘输入原始字节写入 PTY。
#[frb(sync)]
pub fn terminal_write(id: i64, data: Vec<u8>) -> Result<(), String> {
    terminal::write(id, &data).map_err(|e| e.to_string())
}

/// 调整终端窗口大小（行列），用于随面板尺寸回传。
#[frb(sync)]
pub fn terminal_resize(id: i64, rows: u32, cols: u32) -> Result<(), String> {
    terminal::resize(id, rows, cols).map_err(|e| e.to_string())
}

/// 结束会话并回收（kill 子进程 + 关闭 reader）。
#[frb(sync)]
pub fn terminal_kill(id: i64) -> Result<(), String> {
    terminal::kill(id).map_err(|e| e.to_string())
}

/// 订阅某会话的输出流；会话结束 / Dart 取消订阅时自然收尾。每个会话只允许挂一次。
pub async fn terminal_open_stream(id: i64, sink: StreamSink<TerminalChunk>) -> Result<(), String> {
    let mut rx = match terminal::take_output(id) {
        Ok(rx) => rx,
        Err(e) => return Err(e.to_string()),
    };
    while let Some(bytes) = rx.recv().await {
        if sink.add(TerminalChunk { bytes }).is_err() {
            break; // Dart 侧已 cancel，停止推送
        }
    }
    Ok(())
}
