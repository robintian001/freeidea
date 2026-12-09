---
kind: dependency_management
name: Flutter + Rust 双语言依赖管理（pubspec + Cargo + Cargokit）
category: dependency_management
scope:
    - '**'
source_files:
    - pubspec.yaml
    - pubspec.lock
    - rust/Cargo.toml
    - rust/Cargo.lock
    - rust_builder/pubspec.yaml
    - rust_builder/pubspec.lock
    - flutter_rust_bridge.yaml
---

## 1. 使用的系统/工具

本仓库是一个 Flutter 应用 + Rust 后端 crate 的混合工程，依赖管理由三个子系统协作完成：

- **Dart/Flutter 层**：使用 `pub` 包管理器，声明在根目录 `pubspec.yaml` 与插件子包 `rust_builder/pubspec.yaml` 中，锁定版本在对应的 `pubspec.lock`。
- **Rust 层**：使用 `cargo` 包管理器，声明在 `rust/Cargo.toml`，锁定版本在 `rust/Cargo.lock`。
- **原生库桥接**：通过 `flutter_rust_bridge`（Dart 侧 `2.13.0`，Rust 侧 `=2.13.0`）生成 FFI 绑定，并通过 `rust_builder` 中的 **Cargokit** 在 Android/iOS/macOS/Linux/Windows 五个平台上编译并链接 Rust `cdylib`。

## 2. 关键文件

| 文件 | 作用 |
| --- | --- |
| `pubspec.yaml` | 主应用依赖声明，`publish_to: 'none'` 禁止发布到 pub.dev；`environment.sdk: ^3.14.2` |
| `pubspec.lock` | Dart 依赖锁定文件，所有第三方包来源为 `https://pub.dev`（`source: hosted`） |
| `rust/Cargo.toml` | Rust crate `rust_lib_freeidea` 声明，`crate-type = ["cdylib", "staticlib"]` |
| `rust/Cargo.lock` | Rust 依赖锁定文件，来源为 `registry+https://github.com/rust-lang/crates.io-index` |
| `rust_builder/pubspec.yaml` | Flutter 插件包装包，`publish_to: none`，声明 `ffiPlugin: true` 于全部平台 |
| `rust_builder/pubspec.lock` | 插件包装包的 Dart 依赖锁定 |
| `flutter_rust_bridge.yaml` | FRB 配置：`rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust` |
| `rust_builder/cargokit/` | 内嵌的 Cargokit，负责跨平台构建 Rust 原生库 |

## 3. 架构与约定

### 3.1 Dart 依赖分层

- **运行时依赖**（`dependencies`）：`flutter_sdk`、`material_ui`、`re_editor`、`highlight`、`flutter_highlight`、`flutter_riverpod`、`hooks_riverpod`、`collection`、`cupertino_icons`、`rust_lib_freeidea`（path 指向 `rust_builder`）、`flutter_rust_bridge`。
- **开发依赖**（`dev_dependencies`）：`flutter_test`、`flutter_lints`、`integration_test`。
- 本地路径依赖 `rust_lib_freeidea` 通过 `path: rust_builder` 引用，而非从 pub.dev 拉取。

### 3.2 Flutter 插件包装模式

`rust_builder` 是一个 `ffiPlugin: true` 的 Flutter 插件包，其职责是：
- 暴露给 Flutter 作为 `rust_lib_freeidea` 包被引用；
- 通过 Cargokit 在构建期调用 `build_tool.dart` 编译 `rust/Cargo.toml` 中的 Rust crate 为各平台 cdylib；
- 在 iOS/macOS 上通过 `.podspec`（`rust_lib_freeidea.podspec`）集成；在 Linux/Windows 上通过 `CMakeLists.txt` 集成。

### 3.3 Flutter Rust Bridge 契约

`flutter_rust_bridge.yaml` 将 Rust 端 `crate::api` 模块导出为 Dart 代码到 `lib/src/rust`。Dart 与 Rust 两侧均固定使用 `flutter_rust_bridge` 的精确版本 `2.13.0`（Dart 用 `^` 前缀但 lockfile 锁定到 `2.13.0`，Rust 用 `=` 精确匹配），保证 FFI 接口一致。

### 3.4 版本约束风格

- Dart 侧普遍使用 caret 范围（如 `^1.1.0`、`^2.5.1`、`^6.0.0`），仅 `flutter_rust_bridge` 在 `pubspec.yaml` 中写死 `2.13.0`。
- Rust 侧对 `flutter_rust_bridge` 使用 `=2.13.0` 精确版本，其他依赖使用宽松范围（`tokio = { version = "1", ... }`、`thiserror = "1"`、`tempfile = "3"`）。
- SDK 约束：Dart `sdk: ^3.14.2`；`rust_builder` 要求 `sdk: '>=3.3.0 <4.0.0'` 且 `flutter: '>=3.3.0'`。

## 4. 约定与约束

- **私有包策略**：两个 `pubspec.yaml` 均设置 `publish_to: 'none'`，表明项目不向 pub.dev 发布。
- **锁文件提交**：`pubspec.lock`、`pubspec.lock`（rust_builder）、`Cargo.lock` 均在仓库中，用于可重复构建。
- **无 vendoring**：未使用 `vendor/` 或 Git submodule 方式引入 Dart/Rust 第三方库；所有第三方依赖来自 `pub.dev` 与 crates.io。
- **无私有注册表**：未发现 `pubspec_overrides.yaml`、`pubspec.yaml` 中的 `dependency_overrides`、`.pub-cache` 自定义源、`Cargo.toml` 中的 `[registries]` 或 `CARGO_REGISTRY_*` 环境变量配置，也未见 `GOPRIVATE` 等 Go 相关变量——本项目不涉及 Go 依赖。
- **FRB 版本强耦合**：Dart 与 Rust 两侧的 `flutter_rust_bridge` 必须保持同一主版本（当前均为 `2.13.0`），否则 FFI 生成代码不兼容。
- **Cargokit 内嵌**：`rust_builder/cargokit/` 随仓库一起分发，构建时直接执行，无需额外下载。
- **注释化依赖**：`pubspec.yaml` 中对 `highlight`、`flutter_highlight` 添加注释说明“暂缓使用：M4 会切换到 Rust tree-sitter”，体现依赖演进规划以注释形式记录。
