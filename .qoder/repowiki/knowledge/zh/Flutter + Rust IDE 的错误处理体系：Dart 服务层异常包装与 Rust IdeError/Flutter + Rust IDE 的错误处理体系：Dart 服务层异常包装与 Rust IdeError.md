---
kind: error_handling
name: Flutter + Rust IDE 的错误处理体系：Dart 服务层异常包装与 Rust IdeError
category: error_handling
scope:
    - '**'
source_files:
    - rust/src/core/error.rs
    - rust/src/api/buffer.rs
    - rust/src/api/fs.rs
    - rust/src/buffer/mod.rs
    - lib/services/editor_service.dart
    - lib/services/fs_service.dart
    - lib/services/project_service.dart
    - lib/editor/code_editor.dart
---

## 1. 整体方案

本仓库是一个 Flutter + Rust 混合工程，错误处理被拆成两层：

- **Rust 侧**：`rust/src/core/error.rs` 定义领域级错误枚举 `IdeError`（基于 `thiserror::Error`），内部 API 使用 `Result<T, IdeError>`；FFI 边界函数（`api/buffer.rs`、`api/fs.rs`）统一退化为 `Result<T, String>`，通过 `impl From<IdeError> for String` 做转换。
- **Dart 侧**：`lib/services/` 下的每个 Service（`EditorService`、`FsService`）作为 frb 生成的 FFI 函数的薄包装，用 `try/catch` 捕获 frb 抛出的原始异常，并重新抛出领域异常 `EditorException` / `FsException`。消费方（如 `lib/editor/code_editor.dart`）捕获这些异常做 UI 反馈或降级。

没有全局的 `runZoned` / `FlutterError.onError` 兜底，也没有中间件式的全局错误处理器——错误是沿着调用栈逐层向上冒泡到 UI 层再决定展示方式。

## 2. 关键文件

| 文件 | 职责 |
| --- | --- |
| `rust/src/core/error.rs` | 定义 `IdeError` 枚举（`Io`、`Wrapped { context, reason }`、`Other(String)`），提供 `wrap()` 构造器，实现 `From<IdeError> for String` |
| `rust/src/api/buffer.rs` | FFI 导出函数，返回 `Result<i64, String>` / `Result<String, String>` 等，把 `IdeError` 转成 `String` |
| `rust/src/api/fs.rs` | FFI 导出函数，同样返回 `Result<T, String>` |
| `rust/src/buffer/mod.rs` | 内部 buffer 管理，使用 `with_buffer(id, f)` 辅助函数统一加锁、查表、返回 `Result<T, IdeError>` |
| `lib/services/editor_service.dart` | Dart 侧 Editor 服务，定义 `EditorException`，每个方法包裹 try/catch 后 throw `EditorException` |
| `lib/services/fs_service.dart` | Dart 侧 FS 服务，定义 `FsException`，每个方法包裹 try/catch 后 throw `FsException` |
| `lib/editor/code_editor.dart` | UI 层示例：捕获 `EditorException`，打印日志并继续编辑（注释说明“回写失败不应打断编辑”） |

## 3. 架构与约定

### 3.1 Rust 侧错误模型

- `IdeError` 是领域内唯一错误类型，通过 `#[derive(Debug, Error)]` 自动生成 `Display`/`Debug`。
- `Io(#[from] std::io::Error)` 自动从 `std::io::Error` 转换。
- `Wrapped { context, reason }` 用于在调用链中追加上下文信息，配合 `IdeError::wrap(context, reason)` 构造。
- `Other(String)` 兜底任意字符串错误。
- FFI 边界不暴露 `IdeError`，而是 `Result<T, String>`，由 `From<IdeError> for String` 完成序列化。这使 frb 生成的 Dart 代码只看到普通异常。
- 内部 API 普遍返回 `Result<T, IdeError>`，例如 `buffer/mod.rs` 中的 `open`、`get_text`、`edit`、`undo`、`redo` 等。
- `with_buffer` 辅助函数集中处理 `Mutex` 加锁失败（`map_err(|_| IdeError::Other("buffer registry poisoned"))`）和未知 id（`ok_or_else(|| IdeError::Other(format!("unknown buffer id {id}")))`）两种情况。

### 3.2 Dart 侧异常包装模式

`EditorService` 与 `FsService` 采用完全一致的模板：

```dart
class XxxException implements Exception {
  final String message;
  const XxxException(this.message);
  @override
  String toString() => 'XxxException: $message';
}
```

每个方法形如：

```dart
ReturnType method(...) {
  try {
    return frbGeneratedFunction(...);
  } catch (e) {
    throw XxxException('frbFunctionName(...) failed: $e');
  }
}
```

异常消息统一格式为 `<frb函数名>(...) failed: <原始异常>`，便于定位是哪个 FFI 调用失败。

两个 Service 都通过 Riverpod Provider 暴露实例（`editorServiceProvider`、`fsServiceProvider`），方便测试替换为 fake 实现（见 `test/support/fake_editor_service.dart`、`fake_fs_service.dart`）。

### 3.3 UI 层消费约定

UI 层捕获 `EditorException` / `FsException`，当前实现以 `print` 日志为主（`code_editor.dart` 中 `print('buffer edit failed for ${widget.path}: $e')`），并在注释中明确“回写失败不应打断编辑”，即允许视图与 buffer 暂时不一致，留待后续 M2 用事件流兜底。Service 类注释也指出“UI 捕获后可展示到 SnackBar / 状态栏”，这是预期的最终呈现位置，但尚未落地。

## 4. 观察到的约定与约束

- **FFI 边界必须返回 `Result<T, String>`**：`rust/src/core/error.rs` 的文档注释明确说明“FFI 边界依旧用 `Result<T, String>`，通过 `From<IdeError> for String` 转换”。
- **Dart 服务方法必须用 try/catch 包装 frb 调用并抛出对应 `*Exception`**：`editor_service.dart` 与 `fs_service.dart` 中每个方法都遵循该模式，且注释说明目的是“把 frb 抛出的原始异常统一转成 [EditorException]/[FsException]”。
- **Service 方法名不得与 frb 顶层函数同名**：两个 Service 的注释都强调“命名与 frb 顶层函数不同（...），避免方法体内调用同名函数被解析成自身递归”。
- **坐标一律 UTF-16 (line,col)**：`editor_service.dart` 注释写明“坐标一律 UTF-16 (line,col)，与 Rust 侧契约一致”。
- **`close` 与 `registry().lock()` 失败的特殊处理**：`buffer/mod.rs` 中 `close(id)` 对 `lock()` 失败直接返回 `false`，而非抛错，与 `with_buffer` 抛 `IdeError` 的行为不同——这是有意为之的宽松语义。
- **无全局错误拦截**：仓库中没有 `runZoned`、`FlutterError.onError`、`Zone.current` 等全局错误处理器，错误传播依赖调用栈冒泡。
- **无 panic/recover 策略**：Rust 侧未发现 `panic!` 的使用（搜索未命中），全部走 `Result` 路径。
- **日志输出点分散**：除 Service 层外，UI 层直接使用 `print`（`code_editor.dart`），另有 `lib/app/diagnostics.dart` 注释提到“保持函数简单，避免到处直接依赖 print/debugPrint”，说明存在将日志收敛的意图但尚未完全落地。
