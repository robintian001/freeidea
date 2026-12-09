---
kind: external_dependency
name: Flutter ↔ Rust FFI 桥（flutter_rust_bridge 2.x）
slug: flutter-rust-bridge
category: external_dependency
category_hints:
    - sdk_real_api
    - framework_behavior
scope:
    - '**'
---

### 集成点
- Codegen 配置在 `flutter_rust_bridge.yaml`：`rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust`。
- 产物位于 `lib/src/rust/`（`frb_generated.dart`、`frb_generated.io.dart`、`frb_generated.web.dart`、`api/fs.dart`、`api/simple.dart`），**禁止手改**。

### 使用约定（稳定模式）
- 修改 `rust/src/api/**` 后必须重跑 `flutter_rust_bridge_codegen generate` 并把 `lib/src/rust/` 的 diff 一起提交。

### 已知坑
- `thiserror` 字段名不能叫 `source`（会被自动当成 `std::error::Error` 源），`core/error.rs` 已改名绕过。
- frb 2 对 u64/i64 的标准映射是 `BigInt` / `PlatformInt64`，Dart 侧 `FileNode.size`、`modifiedMs` 要注意类型。
- Web target 目前不可用（见 Flutter 卡片），`frb_generated.web.dart` 存在但不参与构建。

### 构建链路
- `cargokit`（`rust_builder/cargokit/`）把 `cargo build` 挂到 `flutter build` 之前，产物安装到 `build/linux/x64/debug/bundle/lib/librust_lib_freeidea.so`。