---
kind: configuration_system
name: 配置系统 — Flutter/Rust 工程级构建与平台配置
category: configuration_system
scope:
    - '**'
source_files:
    - pubspec.yaml
    - analysis_options.yaml
    - flutter_rust_bridge.yaml
    - rust/Cargo.toml
    - rust/deny.toml
    - lib/main.dart
    - lib/app/bootstrap.dart
    - lib/app/freeidea_app.dart
    - lib/app/theme.dart
    - lib/services/project_service.dart
    - .github/workflows/ci.yml
---

## 概述

FreeIDEA 是一个 Flutter + Rust 混合工程，其“配置”并非运行时 Settings/FeatureFlag 体系（`lib/app/bootstrap.dart` 中明确注释“未来这里会加：Settings 预加载、日志器初始化、崩溃上报”），而是集中在**构建期 / 平台层**的声明式配置文件。当前仓库没有 `*.env*`、`application.properties`、`config/` 目录或任何 dotenv 依赖；所有可配置项以 YAML/TOML 清单形式声明。

## 关键配置文件

- **`pubspec.yaml`**：Flutter/Dart 包清单。定义 `name: freeidea`、`version: 1.0.0+1`、`environment.sdk: ^3.14.2`、`publish_to: 'none'`（禁止误发到 pub.dev）。依赖通过 `dependencies` / `dev_dependencies` 两段声明，其中 `rust_lib_freeidea` 以 `path: rust_builder` 引用本地 Rust 桥接包，`flutter_rust_bridge: 2.13.0` 固定版本。`flutter.assets` / `flutter.fonts` 段为空，说明当前无静态资源与自定义字体。
- **`analysis_options.yaml`**：Dart analyzer 配置。`include: package:flutter_lints/flutter.yaml`，并 `exclude` 掉 `build/**`、`android/**`、`ios/**`、`web/**`、`windows/**`、`macos/**`、`linux/**`、`.widget_preview/**`、`rust_builder/cargokit/**`、`fixtures/**`。全局 `errors.deprecated_member_use: ignore` 与 `deprecated_member_use_from_same_package: ignore`，原因是本地 forked Flutter SDK 对 `package:flutter/material.dart` 加了 `@Deprecated`，而项目刻意直接使用它。
- **`flutter_rust_bridge.yaml`**：FRB 代码生成配置，仅 3 行——`rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust`。该文件驱动 `frb_generated.dart` 等 Dart FFI 桩代码生成到 `lib/src/rust`。
- **`rust/Cargo.toml`**：Rust crate 清单（路径为 `rust/Cargo.toml`，非根目录）。
- **`rust/deny.toml`**：cargo-deny 策略文件，是仓库中最接近“安全策略配置”的部分。约束包括：
  - `[graph] targets` 限定四个目标三元组：`x86_64-unknown-linux-gnu`、`aarch64-apple-darwin`、`x86_64-apple-darwin`、`x86_64-pc-windows-msvc`，且 `all-features = true`。
  - `[licenses] allow` 白名单：MIT、Apache-2.0、Apache-2.0 WITH LLVM-exception、BSD-2-Clause、BSD-3-Clause、ISC、Unicode-DFS-2016、Zlib、MPL-2.0、CC0-1.0、OpenSSL；`unlicensed = "deny"`，`confidence-threshold = 0.8`。
  - `[advisories] yanked = "warn"`，`ignore = []`（已知 RUSTSEC 漏洞必须升级或显式豁免）。
  - `[bans] multiple-versions = "warn"`，`wildcards = "allow"`，`deny = []`，`skip = []`。
  - `[sources] unknown-registry = "deny"`，`unknown-git = "warn"`，`allow-registry = ["https://github.com/rust-lang/crates.io-index"]`，`allow-git = []` —— 只允许 crates.io 与官方 index，私有 git 依赖需显式白名单。
- **`AGENTS.md`**：约定文档，声明“组件里禁止出现 `Color(0xFF...)` 十六进制字面量，一律引用 `app/theme.dart` 中的语义 token”，间距走 4px 网格。

## 架构与约定

1. **启动装配集中在一处**：`lib/main.dart` 仅调用 `bootstrap()`；`lib/app/bootstrap.dart` 负责 `WidgetsFlutterBinding.ensureInitialized()` → `await RustLib.init()` → `runApp(ProviderScope(...))`。主题由 `lib/app/freeidea_app.dart` 的 `MaterialApp(theme: freeideaDarkTheme())` 注入，`freeideaDarkTheme()` 定义在 `lib/app/theme.dart`。
2. **主题即唯一真源**：`lib/app/theme.dart` 提供 `IdeColors`（background/panel/header/accent/selection/folder/textPrimary…）与 `IdeSpacing`（xxs=2, xs=4, sm=6, md=8, lg=12, xl=16 及 menuBarHeight=30、toolWindowHeaderHeight=28、tabBarHeight=32、statusBarHeight=25）。组件内不得硬编码 hex 色值。
3. **Riverpod 作为运行时状态容器**：`projectRootProvider` 初始值为 `Directory.current.path`，`fileTreeProvider` 用 `FutureProvider.autoDispose.family<List<FileNode>, String>` 按目录路径懒加载。`lib/services/project_service.dart` 注释写明 M3 起会把项目根改为从 settings 读取。
4. **Rust 侧无运行时配置**：`rust/src/lib.rs` 与 `rust/src/api/` 模块未暴露配置 API；FRB 生成的 `lib/src/rust/frb_generated.dart` 仅提供 `ExternalLibraryLoaderConfig`（`kDefaultExternalLibraryLoaderConfig`）用于 cdylib 加载，不涉及业务配置。
5. **CI 校验**：`.github/workflows/ci.yml` 执行 `cargo deny check`，把 `rust/deny.toml` 的策略强制纳入流水线。

## 约定与约束

- **禁止发布到 pub.dev**：`pubspec.yaml` 中 `publish_to: 'none'`。
- **Dart SDK 锁定**：`environment.sdk: ^3.14.2`。
- **分析器排除规则**：`analysis_options.yaml` 的 `analyzer.exclude` 列表（build/android/ios/web/windows/macos/linux/.widget_preview/rust_builder/cargokit/fixtures）为硬性排除，不在这些目录下运行 lint。
- **废弃成员使用被全局忽略**：`analyzer.errors.deprecated_member_use` 与 `from_same_package` 均设为 `ignore`，原因见文件内注释（本地 forked SDK 对 material 加了 @Deprecated）。
- **主题 token 强制规范**：`lib/app/theme.dart` 顶部注释 + `AGENTS.md` 共同约定组件内禁用 `Color(0xFF...)` 字面量，颜色与间距统一走 `IdeColors` / `IdeSpacing`。
- **Rust 依赖许可白名单**：`rust/deny.toml` 的 `[licenses].allow` 为白名单模式，新增依赖若不在列表中会导致 `cargo deny check` 失败。
- **Rust 依赖来源限制**：`[sources]` 只允许 `crates.io-index`，未知 registry 直接 `deny`，未知 git 源 `warn`，`allow-git = []`。
- **目标平台限定**：`[graph].targets` 仅上述四个 triple，跨平台编译受此约束。
- **项目根默认行为**：`lib/services/project_service.dart` 中 `projectRootProvider` 初始取 `Directory.current.path`，注释指明 M3 起改为从 settings 读取——当前尚未实现。
- **无运行时配置加载逻辑**：仓库中不存在 `.env`、`settings.json`、`application.properties` 或任何 dotenv 相关代码；`bootstrap.dart` 中“未来这里会加：Settings 预加载…”表明该能力尚未落地。

## 结论

本仓库的“配置系统”目前仅覆盖**构建期与平台层**：`pubspec.yaml`（Dart 依赖/SDK）、`analysis_options.yaml`（lint 规则）、`flutter_rust_bridge.yaml`（FRB 生成路径）、`rust/Cargo.toml` + `rust/deny.toml`（Rust 依赖与合规策略）。应用运行时配置（Settings、FeatureFlag、日志器、崩溃上报）仍处于规划阶段，`lib/app/bootstrap.dart` 已预留扩展点但尚未实现。