---
kind: build_system
name: Flutter + Rust 双语言构建与 CI 门禁
category: build_system
scope:
    - '**'
source_files:
    - .github/workflows/ci.yml
    - pubspec.yaml
    - rust/Cargo.toml
    - rust_builder/pubspec.yaml
    - flutter_rust_bridge.yaml
    - AGENTS.md
---

## 1. 使用的构建系统

本项目是 **Flutter（Dart）+ Rust** 双语言工程，构建由两条独立流水线组成：

- **Flutter 侧**：使用 Flutter SDK 3.50.2（`pubspec.yaml` 中 `sdk: ^3.14.2`），通过 `flutter pub get / analyze / test / build` 完成依赖解析、静态分析与测试；桌面端产物由 `flutter build linux --debug` 生成。
- **Rust 侧**：使用 Cargo（edition 2021），crate 类型为 `cdylib` + `staticlib`，供 Flutter 通过 FFI 链接。
- **FFI 绑定**：通过 `flutter_rust_bridge` 2.13.0 在 `rust/src/api/**` 与 `lib/src/rust/**` 之间双向生成代码，配置位于根目录的 `flutter_rust_bridge.yaml`（`rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust`）。
- **跨平台打包**：Rust 库以 Flutter plugin 形式发布——`rust_builder/pubspec.yaml` 声明 `ffiPlugin: true` 并覆盖 android/ios/linux/macos/windows 五个平台，实际编译由 `rust_builder/cargokit/` 下的 Gradle/CMake/podspec 脚本驱动。
- **CI**：`.github/workflows/ci.yml` 定义三个 job：`flutter`（analyze + test）、`rust`（fmt + clippy + test + deny）、`frb-codegen-sync`（校验 frb 生成物未漂移）。桌面产物构建因依赖 GTK/WSLg 等原生环境，明确被排除出 CI。