---
kind: dependency_management
name: Flutter + Rust 双语言依赖管理（pubspec/Cargo + lockfile + cargo-deny）
category: dependency_management
scope:
    - '**'
source_files:
    - pubspec.yaml
    - pubspec.lock
    - rust/Cargo.toml
    - rust/Cargo.lock
    - rust/deny.toml
    - rust_builder/pubspec.yaml
    - rust_builder/pubspec.lock
    - flutter_rust_bridge.yaml
    - .github/workflows/ci.yml
---

## 1. 使用的系统/工具

本项目是 Flutter + Rust 混合工程，依赖管理由两套独立的包管理器共同承担：

- Dart / Flutter 侧：使用 `pub`（`pubspec.yaml` + `pubspec.lock`），通过 SDK 源 `sdk: flutter` 获取 Flutter 框架，通过 hosted 源 `https://pub.flutter-io.cn` 获取第三方包。
- Rust 侧：使用 `Cargo`（`rust/Cargo.toml` + `rust/Cargo.lock`），从 crates.io 拉取 crate，并通过 `cargo-deny` 做安全与许可证检查。
- FFI 桥接：`flutter_rust_bridge`（Dart 2.13.0 ↔ Rust =2.13.0）在两端各声明一次版本，保持 ABI 对齐。
- 构建期工具：CI 中额外安装 `flutter_rust_bridge_codegen`（2.13.0 --locked）用于重新生成绑定代码。

## 2. 关键文件

- `pubspec.yaml` — Flutter 应用主依赖清单，`publish_to: 'none'` 禁止发布到 pub.dev；`environment.sdk: ^3.14.2` 约束 Dart SDK。
- `pubspec.lock` — Dart 依赖锁定文件，所有 hosted 包来源为 `https://pub.flutter-io.cn`，包含 sha256 校验。
- `rust/Cargo.toml` — Rust crate 定义，`crate-type = ["cdylib", "staticlib"]` 输出原生库供 Flutter 加载。
- `rust/Cargo.lock` — Cargo 依赖锁定文件（version=4），来源 `registry+https://github.com/rust-lang/crates.io-index`。
- `rust/deny.toml` — cargo-deny 配置（存在但未在 CI 中单独引用，仅作为仓库资产）。
- `rust_builder/pubspec.yaml` — 本地路径插件 `rust_lib_freeidea`，`publish_to: none`，通过 `ffiPlugin: true` 声明多平台 FFI 插件。
- `flutter_rust_bridge.yaml` — FRB 代码生成配置：`rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust`。
- `.github/workflows/ci.yml` — CI 门禁，同时运行 Flutter analyze/test 与 Rust fmt/clippy/test/deny。

## 3. 架构与约定

### 3.1 双锁文件策略

- Dart 侧：`pub get` 生成 `pubspec.lock`，提交到仓库，保证可复现构建。CI 中直接执行 `flutter pub get`。
- Rust 侧：`cargo build` 生成 `Cargo.lock`，提交到仓库。CI 中先 `cargo install --locked cargo-deny` 再执行 `cargo deny check`。

### 3.2 版本约束风格

- Dart 侧普遍使用 caret 范围（如 `^0.10.0`、`^2.5.1`、`^6.0.0`），但关键跨语言依赖使用精确版本：`flutter_rust_bridge: 2.13.0`（无 `^`）。
- Rust 侧对 `flutter_rust_bridge` 使用等号版本 `=2.13.0`，其余使用宽松范围（`tokio = { version = "1", ... }`、`thiserror = "1"`、`ropey = "1"`）。
- 注释中记录了升级原因（如 `re_editor: ^0.10.0` 注释说明 0.8.0 与 Flutter 3.50 的 `TextInputClient.onFocusReceived` 不兼容）。

### 3.3 本地路径插件

`pubspec.yaml` 中通过 `path: rust_builder` 引用 `rust_lib_freeidea`，该插件在 `rust_builder/pubspec.yaml` 中以 `ffiPlugin: true` 声明 Android/iOS/Linux/macOS/Windows 五端 FFI 支持，实际 Rust 源码位于 `rust/` 目录，由 cargokit 在构建时编译。

### 3.4 FRB 生成物同步约定

`.github/workflows/ci.yml` 中的 `frb-codegen-sync` job 会：
1. 安装 `flutter_rust_bridge_codegen --version 2.13.0 --locked`；
2. 执行 `flutter_rust_bridge_codegen generate`；
3. 比较 `git diff --quiet -- rust/src/frb_generated.rs lib/src/rust`，不一致则失败。

这构成一条硬约束：修改 `rust/src/api/**` 后必须重新生成绑定并提交生成物（见 CI 注释引用的 AGENTS.md 约定）。

### 3.5 私有/镜像源

`pubspec.lock` 中所有 hosted 包的 `url` 均为 `https://pub.flutter-io.cn`，表明项目通过国内镜像源解析 Dart 包；Rust 侧未配置私有 registry，直接使用 crates.io。

## 4. 约定与约束

- **Dart 依赖**：统一在根 `pubspec.yaml` 的 `dependencies` / `dev_dependencies` 中声明，SDK 依赖使用 `sdk: flutter` 形式，第三方包使用 `^` 语义化版本，跨语言依赖 `flutter_rust_bridge` 使用精确版本 `2.13.0`。
- **Rust 依赖**：统一在 `rust/Cargo.toml` 的 `[dependencies]` 中声明，FRB 使用 `=2.13.0` 精确版本，其他 crate 使用 `"1"` 等主版本号范围。
- **锁文件**：`pubspec.lock` 与 `Cargo.lock` 均提交到仓库，作为可复现构建的依据。
- **禁止发布**：`pubspec.yaml` 与 `rust_builder/pubspec.yaml` 均设置 `publish_to: 'none'`，避免误发。
- **FRB 生成物同步**：CI 强制要求 `rust/src/frb_generated.rs` 与 `lib/src/rust/**` 与手写 API 一致，否则构建失败。
- **安全扫描**：CI 中 `cargo deny check` 对 Rust 依赖进行安全与许可证检查（deny.toml 提供规则）。