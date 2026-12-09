---
kind: build_system
name: Flutter + Rust 混合构建系统（Cargokit + flutter_rust_bridge）
category: build_system
scope:
    - '**'
source_files:
    - pubspec.yaml
    - flutter_rust_bridge.yaml
    - rust/Cargo.toml
    - rust_builder/pubspec.yaml
    - rust_builder/cargokit/build_tool/pubspec.yaml
    - rust_builder/cargokit/README
    - android/app/build.gradle.kts
    - linux/flutter/CMakeLists.txt
    - windows/flutter/CMakeLists.txt
---

## 1. 整体构建体系

本项目是一个 Flutter 应用（`freeidea`）+ Rust 后端 crate（`rust_lib_freeidea`）的混合工程，构建系统由三层组成：

- **Flutter/Dart 层**：以 `pubspec.yaml` 为入口，通过 `flutter pub get` / `flutter build` 驱动；依赖 `flutter_rust_bridge: 2.13.0`。
- **Rust 层**：`rust/Cargo.toml` 声明 crate 类型为 `cdylib` + `staticlib`，使用 `flutter_rust_bridge = "=2.13.0"` 与 Dart 侧严格对齐版本。
- **桥接/原生构建层**：`rust_builder/` 是一个 Flutter FFI 插件包，内嵌 Cargokit（`rust_builder/cargokit/`），负责在 Android/iOS/macOS/Linux/Windows 上编译 Rust cdylib 并链接到宿主应用。

没有自定义 Makefile、Dockerfile 或 CI 流水线文件——所有构建均由 Flutter toolchain 与 Cargokit 完成。

## 2. 关键文件

| 文件 | 作用 |
|---|---|
| `pubspec.yaml` | Dart 依赖与版本（`version: 1.0.0+1`，`sdk: ^3.14.2`），声明 `rust_lib_freeidea` 路径依赖 |
| `flutter_rust_bridge.yaml` | FRB 配置：`rust_input: crate::api`，`rust_root: rust/`，`dart_output: lib/src/rust` |
| `rust/Cargo.toml` | Rust crate 定义，`crate-type = ["cdylib", "staticlib"]`，`edition = "2021"` |
| `rust_builder/pubspec.yaml` | FFI 插件声明，`plugin.ffiPlugin: true` 覆盖 android/ios/linux/macos/windows 五个平台 |
| `rust_builder/cargokit/build_tool/pubspec.yaml` | Cargokit 内部 `build_tool` 包的 pinned 依赖清单 |
| `android/app/build.gradle.kts` | Android Gradle 配置，`compileSdk/targetSdk/minSdk` 取自 Flutter，`versionCode/versionName` 来自 `pubspec.yaml` |
| `linux/flutter/CMakeLists.txt` | Linux 端 Flutter CMake 集成（GTK/GLIB/GIO） |
| `windows/flutter/CMakeLists.txt` | Windows 端 Flutter CMake 集成（wrapper app/plugin） |
| `macos/Runner/Configs/*.xcconfig` | macOS 调试/发布/警告 xcconfig |
| `ios/Runner/Info.plist` / `macos/Runner/Info.plist` | 各平台 Info.plist |

## 3. 架构与约定

### 3.1 双 crate + FFI 插件模式

- Dart 侧通过 `path: rust_builder` 引用 `rust_lib_freeidea` 插件包。
- `rust_builder/pubspec.yaml` 中 `plugin.platforms` 显式列出全部 5 个平台并设置 `ffiPlugin: true`，使 Flutter 知道这是一个 FFI 插件。
- `flutter_rust_bridge.yaml` 将 `rust/` 下的 `crate::api` 模块作为 FRB 输入，生成代码输出到 `lib/src/rust`。FRB 是跨语言契约的唯一来源。

### 3.2 Cargokit 负责跨平台 Rust 编译

`rust_builder/cargokit/` 是官方 Cargokit 的拷贝（README 明确标注 "This is copied from Cargokit"），包含：
- `cmake/cargokit.cmake` —— Linux/Windows CMake 集成
- `gradle/plugin.gradle` —— Android Gradle 集成
- `build_pod.sh` —— macOS/iOS Pod 集成
- `run_build_tool.sh` / `run_build_tool.cmd` —— 调用 `build_tool/bin/build_tool.dart`

`build_tool/pubspec.yaml` 中的依赖被刻意 pin 版本（注释说明 "these are pinned on purpose because the bundle_tool_runner doesn't have pubspec.lock"），保证离线可复现。

### 3.3 平台原生工程由 Flutter 脚手架生成

`android/`、`ios/`、`macos/`、`windows/`、`linux/` 均为 Flutter 生成的原生宿主工程，各自维护自己的 Gradle/CMake/Xcode 配置，但都通过 `flutter { source = "../.." }` 或 `tool_backend` 指向根项目。

### 3.4 版本与产物约定

- Dart 应用版本统一写在 `pubspec.yaml` 的 `version: 1.0.0+1`。
- Android `versionCode` / `versionName` 直接引用 `flutter.versionCode` / `flutter.versionName`（见 `android/app/build.gradle.kts` 第 28-29 行）。
- Rust crate 版本独立（`rust/Cargo.toml` 中 `version = "0.1.0"`），与 Dart 版本不耦合。
- 构建产物位于根目录 `build/`（Flutter 默认输出）以及各平台原生工程的 `build/` 子目录。

## 4. 约定与约束

- **FRB 版本强绑定**：`pubspec.yaml` 中 `flutter_rust_bridge: 2.13.0` 与 `rust/Cargo.toml` 中 `flutter_rust_bridge = "=2.13.0"` 必须保持一致，否则 FFI 契约不匹配。
- **Rust crate 类型固定**：`rust/Cargo.toml` 中 `crate-type = ["cdylib", "staticlib"]`，同时产出动态库与静态库供不同平台链接。
- **FFI 插件五平台全覆盖**：`rust_builder/pubspec.yaml` 的 `plugin.platforms` 必须保持 android/ios/linux/macos/windows 五个平台均声明 `ffiPlugin: true`，新增平台需同步修改。
- **Cargokit 依赖不可升级**：`rust_builder/cargokit/build_tool/pubspec.yaml` 中的依赖被显式 pin，注释说明原因是 `bundle_tool_runner` 没有 `pubspec.lock`，因此升级会破坏离线构建。
- **Android Java/Kotlin 目标版本**：`android/app/build.gradle.kts` 强制 `sourceCompatibility` / `targetCompatibility` = `JavaVersion.VERSION_17`，Kotlin `jvmTarget = JVM_17`。
- **Flutter SDK 版本范围**：`pubspec.yaml` 要求 `sdk: ^3.14.2`，`rust_builder/pubspec.yaml` 要求 `sdk: '>=3.3.0 <4.0.0'`。
- **无 CI/容器化脚本**：仓库未包含 `.github/workflows`、`Dockerfile`、`Makefile` 等自动化构建脚本，构建完全依赖本地 Flutter toolchain 与 Cargokit。
- **lint 配置**：`analysis_options.yaml` 启用 `flutter_lints`；Rust 侧 `[lints.rust] unexpected_cfgs = { level = "warn", check-cfg = ['cfg(frb_expand)'] }` 要求识别 FRB 扩展 cfg。

## 5. 测试相关构建

- `test_driver/integration_test.dart` 与 `integration_test/simple_test.dart` 提供 UI 冒烟测试。
- `test/workbench/idea_shell_test.dart` 提供 Workbench 单元测试。
- 这些测试通过 `flutter test` / `flutter drive` 运行，不引入额外构建步骤。
