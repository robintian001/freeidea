---
kind: error_handling
name: 跨语言错误处理：Rust thiserror + Dart FsException 统一异常包装
category: error_handling
scope:
    - '**'
source_files:
    - rust/src/core/error.rs
    - rust/src/api/fs.rs
    - lib/services/fs_service.dart
    - lib/src/rust/frb_generated.dart
---

## 1. 系统/方法概述

FreeIDE 采用「Flutter UI + Rust FFI」双语言架构，错误处理沿 FFI 边界分为两层：

- **Rust 侧**：使用 `thiserror` 定义领域错误枚举 `IdeError`（位于 `rust/src/core/error.rs`），并通过 `Result<T, String>` 作为 FFI 暴露的返回类型。
- **Dart 侧**：在 `lib/services/fs_service.dart` 中定义统一的 `FsException`，把 frb 抛出的原始异常统一捕获并包装为业务异常，供上层 UI 通过 `SnackBar` / 状态栏展示。

FFI 层不传递结构化错误对象，而是将 `String` 作为错误载体；Dart 侧再将其转换为强类型异常。该设计由 `error.rs` 中的注释明确说明："FFI 边界依旧用 `Result<T, String>`，通过 `From<IdeError> for String` 转换"。

## 2. 关键文件与包

- `rust/src/core/error.rs` — 核心错误类型 `IdeError` 及 `wrap()` 辅助构造、`From<IdeError> for String` 实现。
- `rust/src/api/fs.rs` — FFI 暴露的文件系统 API，函数签名统一为 `-> Result<String, String>` / `-> Result<Vec<FileNode>, String>`，错误以 `String` 返回。
- `lib/services/fs_service.dart` — Dart 侧薄包装层，定义 `FsException` 并统一捕获 frb 异常。
- `lib/src/rust/frb_generated.dart` — flutter_rust_bridge 生成的绑定代码，其中 `decodeErrorData: null` 表示错误解码器未启用，错误以原生异常形式抛出。

## 3. 架构与约定

### 3.1 Rust 侧错误模型

`IdeError` 是一个 `#[derive(Debug, Error)]` 枚举，当前包含三个变体：

| 变体 | 含义 | 格式化 | 来源 | 用途 |
| --- | --- | --- | --- | --- |
| `Io(#[from] std::io::Error)` | I/O 错误 | `io: {0}` | `std::io::Error` | 自动 `From` 转换 |
| `Wrapped { context, reason }` | 带上下文的包装错误 | `{context}: {reason}` | 手动 `wrap()` 构造 | 业务上下文增强 |
| `Other(String)` | 兜底字符串错误 | `{0}` | 任意 `String` | 快速占位 |

`IdeError::wrap(context, reason)` 是推荐的构造方式，用于在调用链中逐层附加上下文信息。

### 3.2 FFI 边界约定

所有通过 `flutter_rust_bridge` 暴露给 Dart 的函数都遵循同一签名模式：

```rust
pub fn read_dir_once(path: String) -> Result<Vec<FileNode>, String>
pub fn read_text_head(path: String, max_bytes: u32) -> Result<String, String>
```

错误以 `String` 返回，不直接透传 `IdeError`。`From<IdeError> for String` 使得 `?` 操作符可以直接把 `IdeError` 转为 `String`。

### 3.3 Dart 侧统一异常

`FsService` 对每个 frb 调用做 try/catch 包裹，统一抛出 `FsException`：

```dart
class FsException implements Exception {
  final String message;
  const FsException(this.message);
  @override
  String toString() => 'FsException: $message';
}
```

方法命名刻意与 frb 顶层函数不同（`readDir` / `exists` / `readHead` vs `readDirOnce` / `fileExists` / `readTextHead`），避免递归调用自身。

### 3.4 消费方约定

UI 层通过 Riverpod 的 `fsServiceProvider` 获取 `FsService` 实例，并在需要时 catch `FsException` 展示给用户。服务类注释写明："UI 捕获后可展示到 SnackBar / 状态栏"。

## 4. 观察到的约定与约束

- **FFI 层错误载体固定为 `String`**：`rust/src/api/fs.rs` 中所有导出函数返回 `Result<_, String>`，这是由 flutter_rust_bridge 的简单字符串错误策略决定的。
- **非 FFI 路径使用 `IdeError`**：`error.rs` 注释指出 `IdeError` 目前只在非 FFI 路径（`core`、未来的 `psi`/`index`）中使用。
- **`unwrap()` 仅用于测试代码**：搜索结果显示 `unwrap()` 集中在 `rust/src/api/fs.rs` 的 `#[cfg(test)]` 模块内，生产代码走 `Result` 传播。
- **Dart 侧异常统一经 `FsService` 包装**：`lib/services/fs_service.dart` 是唯一集中 catch frb 异常的位置，其他 Dart 文件未发现 `catch_error` / `try_catch` / `FlutterError` / `PlatformException` 的使用。
- **frb 未启用错误数据解码**：`lib/src/rust/frb_generated.dart` 中多处 `decodeErrorData: null`，说明错误以裸异常形式传递，而非结构化数据。
- **无全局 panic/recover 或中间件机制**：仓库中没有 `panic!`（除测试）、`catch_error` 中间件或全局错误处理器，错误处理是逐点显式处理的。

## 5. 局限

- `IdeError` 当前只有 3 个变体，尚未覆盖 IDE 领域的完整错误分类（如解析失败、VCS 错误等），扩展时需新增变体。
- FFI 层错误信息仅为 `String`，丢失了 Rust 侧的错误类型信息，Dart 侧无法区分具体错误类别。
- 没有统一的错误日志记录或上报机制，错误仅被包装后向上传播。