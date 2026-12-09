---
kind: configuration_system
name: FreeIDE 配置系统现状：仅存在构建期与框架级声明，无运行时配置加载层
category: configuration_system
scope:
    - '**'
source_files:
    - pubspec.yaml
    - analysis_options.yaml
    - flutter_rust_bridge.yaml
    - rust/Cargo.toml
    - lib/app/bootstrap.dart
    - lib/app/freeidea_app.dart
    - lib/src/rust/frb_generated.dart
---

## 1. 当前使用的系统与工具

本仓库是一个 Flutter + Rust 双端工程，**尚未实现应用级的运行时配置加载层**。目前与“配置”相关的文件全部属于构建期/平台侧声明式配置，而非运行时可热更新的 Settings / Feature Flag 体系。

- **Flutter/Dart 侧**：`pubspec.yaml`（包名、版本、SDK 约束、依赖）、`analysis_options.yaml`（Dart analyzer/lint 规则）、`flutter_rust_bridge.yaml`（FFI 代码生成契约）。
- **Rust 侧**：`rust/Cargo.toml`（crate 元数据、`cdylib`/`staticlib` 输出类型、`tokio`/`thiserror`/`flutter_rust_bridge` 依赖）。
- **平台侧**：Android `gradle.properties`、iOS/macOS `Configs/*.xcconfig`、Windows/Linux `CMakeLists.txt`、`Info.plist` 等由 Flutter 原生模板生成，不属于业务配置。
- **FFI 桥接**：`flutter_rust_bridge.yaml` 指定 `rust_input: crate::api`、`rust_root: rust/`、`dart_output: lib/src/rust`，生成的 `lib/src/rust/frb_generated.dart` 暴露 `ExternalLibraryLoaderConfig` 与 `kDefaultExternalLibraryLoaderConfig`，用于加载 Rust cdylib。

## 2. 关键文件

| 文件 | 作用 |
|---|---|
| `pubspec.yaml` | Flutter 包清单、`version: 1.0.0+1`、`sdk: ^3.14.2`、`publish_to: 'none'` |
| `analysis_options.yaml` | 继承 `package:flutter_lints/flutter.yaml`，排除 `build/**`、`android/**`、`ios/**`、`web/**`、`windows/**`、`macos/**`、`linux/**`、`rust_builder/cargokit/**`，显式 `ignore` `deprecated_member_use` |
| `flutter_rust_bridge.yaml` | FFI 输入/输出路径约定 |
| `rust/Cargo.toml` | crate `rust_lib_freeidea`，`edition = "2021"`，`crate-type = ["cdylib", "staticlib"]`，`[lints.rust] unexpected_cfgs = { level = "warn", check-cfg = ['cfg(frb_expand)'] }` |
| `lib/app/bootstrap.dart` | 启动装配：`WidgetsFlutterBinding.ensureInitialized()` → `await RustLib.init()` → `runApp(ProviderScope(child: FreeideaApp()))` |
| `lib/app/freeidea_app.dart` | `MaterialApp` + 深色主题色板（`#2B2B2B`、`#3C41`、`#4A88C7`），硬编码在 Widget 内 |
| `lib/main.dart` | 注释说明所有装配逻辑集中在 `bootstrap.dart` |
| `lib/src/rust/frb_generated.dart` | 生成代码，提供 `ExternalLibraryLoaderConfig` 与 `kDefaultExternalLibraryLoaderConfig` |

## 3. 架构与约定

- **启动顺序固定**：`bootstrap.dart` 中按 `ensureInitialized()` → `RustLib.init()` → `ProviderScope` 包裹 `FreeideaApp` 的顺序执行。该顺序是硬性约定，因为 `RustLib.init()` 负责加载 Rust cdylib 并注册 isolate。
- **Riverpod 作为 DI 容器**：`ProviderScope` 在根节点注入服务图，测试中通过 `ProviderScope(overrides: overrides, child: child)` 覆写 provider（见 `test/workbench/idea_shell_test.dart`）。
- **主题/外观为硬编码常量**：`freeidea_app.dart` 中的 `ThemeData` 直接写入颜色常量；注释明确说明未来会抽到独立 `FreeideaTheme` 供 `Settings` 切换主题时替换——即**当前没有运行时 Settings 机制**。
- **Rust 库以 cdylib 形式被 Dart 侧加载**：`Cargo.toml` 的 `crate-type` 同时包含 `cdylib` 和 `staticlib`，Dart 侧通过 `frb_generated.dart` 中的 `ExternalLibraryLoaderConfig` 加载。

## 4. 观察到的约定与约束

- **约定（描述性）**：
  - 所有 Flutter 应用装配逻辑集中在 `lib/app/bootstrap.dart`，`lib/main.dart` 仅做转发。
  - Riverpod 服务图通过顶层 `ProviderScope` 注入，测试通过 `overrides` 参数覆写。
  - FFI 契约通过 `flutter_rust_bridge.yaml` 集中声明，生成代码输出到 `lib/src/rust/`。
  - Lint 规则统一在根目录 `analysis_options.yaml` 中管理，并通过 `include` 复用 `flutter_lints`。
- **约束（有强制力来源）**：
  - `Cargo.toml` 中 `[lints.rust] unexpected_cfgs = { level = "warn", check-cfg = ['cfg(frb_expand)'] }` 使未声明的 `cfg(frb_expand)` 触发警告，这是由 Cargo lint 机制强制的。
  - `analysis_options.yaml` 中 `analyzer.exclude` 列表强制排除平台/构建目录参与静态分析。
  - `pubspec.yaml` 的 `publish_to: 'none'` 阻止意外发布到 pub.dev。
- **缺失项**：仓库中不存在 `.env`、`application.properties`、`settings.yaml`、`config.json` 等运行时配置文件，也没有读取 `Environment`/`SharedPreferences`/`ValueNotifier` 等运行时配置源的代码。`bootstrap.dart` 中注释 `// 未来这里会加：Settings 预加载、日志器初始化、崩溃上报。` 表明该能力尚未实现。

## 5. 结论

该仓库**目前没有运行时配置系统**；现有“配置”仅限于构建期声明文件（`pubspec.yaml`、`Cargo.toml`、`analysis_options.yaml`、`flutter_rust_bridge.yaml`）以及平台侧原生模板。应用主题、版本号等均以硬编码常量或声明式字段存在，`Settings` 相关能力仍停留在注释规划阶段。