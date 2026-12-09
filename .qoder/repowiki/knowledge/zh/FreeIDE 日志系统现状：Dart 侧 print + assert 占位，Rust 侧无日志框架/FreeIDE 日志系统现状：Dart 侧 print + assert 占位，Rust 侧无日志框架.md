---
kind: logging_system
name: FreeIDE 日志系统现状：Dart 侧 print + assert 占位，Rust 侧无日志框架
category: logging_system
scope:
    - '**'
source_files:
    - lib/app/diagnostics.dart
    - lib/main.dart
    - rust_builder/cargokit/build_tool/lib/src/logging.dart
    - rust_builder/cargokit/build_tool/lib/src/build_tool.dart
    - rust/src/core/paths.rs
---

## 1. 使用的系统/方案

本仓库**没有统一的日志框架**。当前实现是零散的、以 `print` 为主的原始输出：

- **Dart / Flutter 层**：仅有一个诊断辅助函数 `lib/app/diagnostics.dart` 中的 `logDiagnostic(tag, message)`，内部通过 `assert(() => print('[$tag] $message'); return true;)()` 实现。注释明确说明这是“M1 只留骨架”，后续才承接启动耗时打印、FFI 错误聚合上报与 DevTools 面板指标。
- **Rust 层**：`rust/src/` 下没有任何 `use log` / `env_logger` / `tracing` / `slog` 等日志 crate 的引入，也没有 `println!` / `debug!` / `info!` 等宏调用（grep 结果为 0）。Rust 侧目前仅通过 flutter_rust_bridge 暴露 API，日志尚未接入。
- **构建工具层（cargokit）**：`rust_builder/cargokit/build_tool/lib/src/logging.dart` 使用 `package:logging/logging.dart` 初始化了 `Logger.root.level = Level.INFO`，并通过 `Logger.root.onRecord.listen(...)` 把记录转发到 stdout，同时提供 `enableVerboseLogging()` 将级别设为 `Level.ALL`。该日志子系统属于 Cargokit 构建工具自身，不属于 FreeIDE 运行时。

## 2. 关键文件

- `lib/app/diagnostics.dart` — Dart 侧唯一的诊断日志入口（`logDiagnostic`），被设计为 Release 构建下的 no-op。
- `lib/main.dart` — 应用入口，仅委托给 `bootstrap()`，未做日志初始化。
- `rust_builder/cargokit/build_tool/lib/src/logging.dart` — Cargokit 自身的 logging 初始化与 root handler。
- `rust_builder/cargokit/build_tool/lib/src/build_tool.dart` — 通过 `--verbose` 选项调用 `enableVerboseLogging()`，并直接 `print` 私钥/公钥用于调试。
- `rust/src/core/paths.rs` — 仅包含 `.runlog` 目录常量，无日志写入逻辑。

## 3. 架构与约定

- **分层隔离**：Dart 业务代码不直接依赖日志框架，而是通过 `diagnostics.dart` 的 `logDiagnostic` 统一打点；该函数用 `assert` 包裹，保证在 release 构建中编译期即被优化掉。
- **Cargokit 独立日志**：构建工具链使用独立的 `package:logging/logging.dart`，通过 `Logger.root` 全局 logger 与 `onRecord` 监听器输出，与 FreeIDE 运行时完全解耦。
- **Rust 侧空白**：Rust crate 目前未集成任何日志后端，所有 Rust 端行为通过 FFI 返回值或异常向 Dart 传递，而非日志。

## 4. 约定与约束

- **Dart 诊断日志必须走 `logDiagnostic`**：`lib/app/diagnostics.dart` 的注释明确要求“保持函数简单，避免到处直接依赖 `print`/`debugPrint`”，因此业务代码应通过该函数打点，而不是裸 `print`。
- **Release 构建下诊断日志为 no-op**：`logDiagnostic` 用 `assert` 包裹 `print`，在 release 模式下断言被跳过，从而不产生运行时开销。
- **Cargokit 日志级别由命令行控制**：`build_tool.dart` 解析 `--verbose` 选项后调用 `enableVerboseLogging()`，将 `Logger.root.level` 从默认的 `Level.INFO` 提升到 `Level.ALL`。
- **Rust 侧尚无日志策略**：当前 Rust 代码未引入日志 crate，也未定义日志级别或结构化字段，属于待实现项。

总结：FreeIDE 当前处于“日志骨架”阶段——Dart 侧仅有 `assert` 包裹的 `print` 占位，Rust 侧完全没有日志框架，只有 Cargokit 构建工具自带基于 `package:logging/logging.dart` 的日志子系统。