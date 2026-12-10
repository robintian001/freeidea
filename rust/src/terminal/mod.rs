//! 集成终端内核（M3）。
//!
//! 设计（对齐 AGENTS.md 硬约定 + buffer 模块风格）：
//! - 生命周期用全局注册表 + 自增 `TerminalId`（i64），由 `api::terminal` 暴露给 Dart。
//! - `portable-pty` 起一个 shell（默认 `$SHELL`，回落 `/bin/sh`），`TERM=xterm-256color`
//!   以便 Dart 侧 xterm.dart 正确渲染颜色 / 光标。
//! - PTY 读是**阻塞 IO**：单独 `std::thread` 读 master 的克隆 reader，塞进
//!   `tokio::sync::mpsc` 无界通道；`api` 侧用 frb StreamSink 把通道排空成 Dart Stream。
//!   通道在无消费者时缓冲，不会丢输出。
//! - 写输入 / resize 经注册表短锁访问；`kill` 移除会话即 drop master → reader 结束 → 通道关闭。

use std::collections::HashMap;
use std::io::{Read, Write};
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Mutex, OnceLock};

use portable_pty::{native_pty_system, Child, CommandBuilder, MasterPty, PtySize};
use tokio::sync::mpsc;

use crate::core::error::IdeError;

static NEXT_ID: AtomicI64 = AtomicI64::new(1);
static REGISTRY: OnceLock<Mutex<HashMap<i64, Session>>> = OnceLock::new();

/// 一个活跃 PTY 会话。master 保活（drop 即关终端）+ 供 resize；writer 写输入；
/// child 供 kill；rx 为输出通道接收端，`take_output` 取出后交给流任务。
struct Session {
    master: Box<dyn MasterPty + Send>,
    writer: Box<dyn Write + Send>,
    child: Box<dyn Child + Send + Sync>,
    rx: Option<mpsc::UnboundedReceiver<Vec<u8>>>,
}

fn registry() -> &'static Mutex<HashMap<i64, Session>> {
    REGISTRY.get_or_init(|| Mutex::new(HashMap::new()))
}

/// u32 行列（frb 侧用 int）夹到 PTY 需要的 u16，至少 1。
fn pty_size(rows: u32, cols: u32) -> PtySize {
    let clamp = |v: u32| v.clamp(1, u16::MAX as u32) as u16;
    PtySize {
        rows: clamp(rows),
        cols: clamp(cols),
        pixel_width: 0,
        pixel_height: 0,
    }
}

fn poison<T>(_: std::sync::PoisonError<T>) -> IdeError {
    IdeError::Other("terminal registry poisoned".into())
}

fn with_session<T>(
    id: i64,
    f: impl FnOnce(&mut Session) -> Result<T, IdeError>,
) -> Result<T, IdeError> {
    let mut guard = registry().lock().map_err(poison)?;
    let s = guard
        .get_mut(&id)
        .ok_or_else(|| IdeError::Other(format!("unknown terminal id {id}")))?;
    f(s)
}

/// 起一个 shell 会话，返回会话 id。`shell` 为空则用 `$SHELL` / `/bin/sh`。
pub(crate) fn start(cwd: &str, shell: Option<&str>, rows: u32, cols: u32) -> Result<i64, IdeError> {
    let pty_system = native_pty_system();
    let pair = pty_system
        .openpty(pty_size(rows, cols))
        .map_err(|e| IdeError::wrap("openpty", e))?;

    let shell = shell
        .map(|s| s.to_string())
        .filter(|s| !s.is_empty())
        .or_else(|| std::env::var("SHELL").ok())
        .unwrap_or_else(|| "/bin/sh".to_string());

    let mut cmd = CommandBuilder::new(&shell);
    if !cwd.is_empty() {
        cmd.cwd(cwd);
    }
    // 透传当前环境，保证 PATH / HOME / 语言等可用；再强制 TERM 供 xterm 渲染。
    for (k, v) in std::env::vars() {
        cmd.env(k, v);
    }
    cmd.env("TERM", "xterm-256color");

    let child = pair
        .slave
        .spawn_command(cmd)
        .map_err(|e| IdeError::wrap("spawn_command", e))?;
    // slave 不再需要：丢弃后当子进程退出时 master 读端才会收到 EOF。
    drop(pair.slave);

    let reader = pair
        .master
        .try_clone_reader()
        .map_err(|e| IdeError::wrap("clone_reader", e))?;
    let writer = pair
        .master
        .take_writer()
        .map_err(|e| IdeError::wrap("take_writer", e))?;

    let (tx, rx) = mpsc::unbounded_channel::<Vec<u8>>();
    std::thread::spawn(move || read_loop(reader, tx));

    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    registry().lock().map_err(poison)?.insert(
        id,
        Session {
            master: pair.master,
            writer,
            child,
            rx: Some(rx),
        },
    );
    Ok(id)
}

/// reader 线程：阻塞读 PTY 输出，原样转发字节块；EOF/错误即结束并 drop tx。
fn read_loop(mut reader: Box<dyn Read + Send>, tx: mpsc::UnboundedSender<Vec<u8>>) {
    let mut buf = [0u8; 8192];
    loop {
        match reader.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => {
                if tx.send(buf[..n].to_vec()).is_err() {
                    break; // 接收端已关闭（会话被 kill）
                }
            }
            Err(ref e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(_) => break,
        }
    }
}

/// 把键盘输入字节写入 PTY。
pub(crate) fn write(id: i64, data: &[u8]) -> Result<(), IdeError> {
    with_session(id, |s| {
        s.writer.write_all(data).map_err(IdeError::Io)?;
        s.writer.flush().map_err(IdeError::Io)
    })
}

/// 调整终端窗口大小（行列）。
pub(crate) fn resize(id: i64, rows: u32, cols: u32) -> Result<(), IdeError> {
    with_session(id, |s| {
        s.master
            .resize(pty_size(rows, cols))
            .map_err(|e| IdeError::wrap("resize", e))
    })
}

/// 取出输出通道接收端（每个会话只允许取一次），交给 frb 流任务排空。
pub(crate) fn take_output(id: i64) -> Result<mpsc::UnboundedReceiver<Vec<u8>>, IdeError> {
    with_session(id, |s| {
        s.rx.take()
            .ok_or_else(|| IdeError::Other("terminal output already attached".into()))
    })
}

/// 结束会话：kill 子进程并从注册表移除（drop master 使 reader 线程收尾）。
pub(crate) fn kill(id: i64) -> Result<(), IdeError> {
    let mut guard = registry().lock().map_err(poison)?;
    match guard.remove(&id) {
        Some(mut s) => {
            let _ = s.child.kill();
            Ok(())
        }
        None => Err(IdeError::Other(format!("unknown terminal id {id}"))),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    /// 起 /bin/sh，喂一条 echo，验证输出通道里能看到标记（PTY + reader 线程工作正常）。
    #[test]
    fn start_shell_echoes_marker() {
        let id = match start("", Some("/bin/sh"), 24, 80) {
            Ok(id) => id,
            Err(e) => {
                // 受限环境（无 /dev/ptmx 等）下跳过而非红，避免 CI 抖动。
                eprintln!("skip: openpty/spawn unavailable: {e}");
                return;
            }
        };
        write(id, b"echo terminal-marker-42\n").unwrap();
        let mut rx = take_output(id).unwrap();

        let mut acc: Vec<u8> = Vec::new();
        let deadline = Instant::now() + Duration::from_secs(5);
        let mut seen = false;
        while Instant::now() < deadline {
            match rx.try_recv() {
                Ok(chunk) => {
                    acc.extend(chunk);
                    if String::from_utf8_lossy(&acc).contains("terminal-marker-42") {
                        seen = true;
                        break;
                    }
                }
                Err(_) => std::thread::sleep(Duration::from_millis(50)),
            }
        }
        kill(id).unwrap();
        assert!(
            seen,
            "terminal output did not contain marker: {:?}",
            String::from_utf8_lossy(&acc)
        );
    }

    #[test]
    fn unknown_id_errors() {
        assert!(write(999_999, b"x").is_err());
        assert!(resize(999_999, 24, 80).is_err());
        assert!(take_output(999_999).is_err());
        assert!(kill(999_999).is_err());
    }
}
