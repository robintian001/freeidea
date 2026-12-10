---
kind: logging_system
name: 日志系统：Dart 侧 print + diagnostics 占位，Rust 侧无结构化日志
category: logging_system
scope:
    - '**'
source_files:
    - lib/app/diagnostics.dart
    - lib/editor/code_editor.dart
    - rust/src/api/fs.rs
    - rust_builder/cargokit/build_tool/lib/src/logging.dart
    - rust_builder/cargokit/build_tool/lib/src/build_tool.dart
    - rust_builder/cargokit/build_tool/lib/src/artifacts_provider.dart
    - rust_builder/cargokit/build_tool/lib/src/build_gradle.dart
    - rust_builder/cargokit/build_tool/lib/src/builder.dart
    - rust_builder/cargokit/build_tool/lib/src/precompile_binaries.dart
    - rust_builder/cargokit/build_tool/lib/src/util.dart
    - rust_builder/cargokit/build_tool/pubspec.yaml
---

## 概述

本仓库的日志输出非常轻量，尚未引入统一的日志框架。Dart 应用层仅使用 `print` 与一个 `assert` 包裹的诊断函数；Rust 引擎侧几乎不使用日志（仅一处 `eprintln!`）。真正的结构化日志能力目前只存在于 `rust_builder/cargokit/build_tool/` 这个构建工具子工程中。

## Dart 应用层

- `lib/app/diagnostics.dart` 定义了唯一的诊断入口 `logDiagnostic(tag, message)`，其实现用 `assert(() { print('[$tag] $message'); return true; }())` 包裹，注释明确说明“打一条 debug 日志，Release 构建里为 no-op”，并强调“保持函数简单，避免到处直接依赖 `print`/`debugPrint`”。该文件顶部注释将其标记为“诊断辅助（占位）”，后续计划承接启动耗时打印、FFI 错误聚合上报、DevTools 面板指标。
- 除 `diagnostics.dart` 外，业务代码中仍有少量裸 `print`：
  - `lib/editor/code_editor.dart` 在 buffer 回写失败时 `print('buffer edit failed for ${widget.path}: $e')`，注释说明“回写失败不应打断编辑”，属于异常路径兜底。
  - `fixtures/hello-dart/lib/main.dart` 是测试 fixture，非生产代码。
- `pubspec.yaml` 未声明任何日志相关依赖（如 `logging`、`logger`、`dio` 等），因此应用层没有第三方日志库。

## Rust 引擎侧

- `rust/src/api/fs.rs` 中有一处 `eprintln!("skip: fixture not found at {}", root.display());`，用于跳过缺失 fixture 的情况，属于调试式 stderr 输出。
- 其余 Rust 源码未发现 `log::`、`tracing`、`slog`、`env_logger`、`log4rs` 等日志 crate 的使用，也没有 `println!` / `eprintln!` 之外的日志调用。

## 构建工具中的 logging 框架（cargokit build_tool）

`rust_builder/cargokit/build_tool/pubspec.yaml` 引入了 `logging: 1.2.0`，并在 `lib/src/logging.dart` 中做了初始化：

- `initLogging()` 将 `Logger.root.level = Level.INFO`，并通过 `Logger.root.onRecord.listen(...)` 把每条记录按行拆分后写入 stdout（SEVERE 级别写入 stderr）。
- 支持两个特殊消息常量 `kSeparator = "--"` 和 `kDoubleSeparator = "=="`，会分别渲染为 `-` 和 `=` 组成的 80 字符分隔线。
- `enableVerboseLogging()` 将根级别提升到 `Level.ALL`，配合 CLI 参数 `--verbose` 启用详细日志。
- 各模块通过 `final log = Logger('xxx')` 创建命名 logger（如 `artifacts_provider`、`build_gradle`、`builder`、`precompile_binaries`、`process`）。

注意：这部分日志逻辑位于 `rust_builder/cargokit/build_tool/`，属于 Flutter/Rust Bridge 的构建工具链，不属于 FreeIDE 运行时应用本身。

## 结论

- **当前状态**：FreeIDE 运行时没有统一的日志系统。Dart 侧以 `print` 为主，辅以 `lib/app/diagnostics.dart` 的 `logDiagnostic` 作为占位诊断入口；Rust 侧仅有单条 `eprintln!`。
- **约束/约定**：`diagnostics.dart` 的注释要求新增诊断信息应通过 `logDiagnostic` 而非直接 `print`/`debugPrint`，且该函数在 Release 下被 `assert` 裁剪为 no-op。
- **已存在但作用域受限**：`logging` 框架仅在 `rust_builder/cargokit/build_tool/` 内部使用，不随应用运行期加载。
- **待办**：`diagnostics.dart` 顶部注释列出后续规划（启动耗时、FFI 错误聚合、DevTools 指标），说明统一日志/诊断体系尚未落地。