# CI/CD流水线

<cite>
**本文引用的文件**   
- [.github/workflows/ci.yml](file://.github/workflows/ci.yml)
- [pubspec.yaml](file://pubspec.yaml)
- [rust/Cargo.toml](file://rust/Cargo.toml)
- [lib/main.dart](file://lib/main.dart)
- [lib/app/bootstrap.dart](file://lib/app/bootstrap.dart)
- [lib/app/freeidea_app.dart](file://lib/app/freeidea_app.dart)
- [lib/project/file_tree_widget.dart](file://lib/project/file_tree_widget.dart)
- [lib/project/file_node.dart](file://lib/project/file_node.dart)
- [lib/services/fs_service.dart](file://lib/services/fs_service.dart)
- [lib/services/project_service.dart](file://lib/services/project_service.dart)
- [lib/editor/editor_area.dart](file://lib/editor/editor_area.dart)
- [lib/src/rust/frb_generated.dart](file://lib/src/rust/frb_generated.dart)
</cite>

## 目录

1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能与构建特性](#性能与构建特性)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)

## 简介

本文聚焦 FreeIDEA 的持续集成与持续交付流水线，说明当前仓库中 `.github/workflows/ci.yml` 如何对 Flutter 与 Rust 两条代码线执行静态检查、单元测试和生成物一致性校验。CI 的目标不是打包桌面产物，而是保证：

- Dart 侧通过 `flutter analyze` 与 `flutter test`。
- Rust 侧通过 `cargo fmt`、`cargo clippy -- -D warnings`、`cargo test` 与 `cargo deny check`。
- flutter_rust_bridge 生成的绑定与手写 API 保持一致，避免提交时遗漏重新生成。

M1 阶段刻意不引入桌面构建任务，因为 Linux 桌面产物需要 GTK / WSLg 等原生环境，暂不在 CI 中运行。

**章节来源**
- [.github/workflows/ci.yml:1-4](file://.github/workflows/ci.yml#L1-L4)

## 项目结构

CI 相关配置集中在 GitHub Actions 工作流文件中；Flutter 与 Rust 的依赖声明分别位于根目录的 `pubspec.yaml` 与 `rust/Cargo.toml`。Dart 入口非常薄，实际初始化由 `lib/app/bootstrap.dart` 完成，Rust 侧 FFI 入口由 `lib/src/rust/frb_generated.dart` 暴露。

```mermaid
graph TB
CI[".github/workflows/ci.yml"]
Flutter["Flutter 任务<br/>analyze + test"]
Rust["Rust 任务<br/>fmt + clippy + test + deny"]
FRB["frb-codegen-sync 任务<br/>重新生成并比对差异"]
Pubspec["pubspec.yaml"]
Cargo["rust/Cargo.toml"]
Bootstrap["lib/app/bootstrap.dart"]
Generated["lib/src/rust/frb_generated.dart"]
CI --> Flutter
CI --> Rust
CI --> FRB
Flutter --> Pubspec
Rust --> Cargo
Bootstrap --> Generated
```

**图表来源**
- [.github/workflows/ci.yml:12-84](file://.github/workflows/ci.yml#L12-L84)
- [pubspec.yaml:1-45](file://pubspec.yaml#L1-L45)
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)
- [lib/app/bootstrap.dart:16-20](file://lib/app/bootstrap.dart#L16-L20)
- [lib/src/rust/frb_generated.dart:19-44](file://lib/src/rust/frb_generated.dart#L19-L44)

**章节来源**
- [.github/workflows/ci.yml:12-84](file://.github/workflows/ci.yml#L12-L84)
- [pubspec.yaml:1-45](file://pubspec.yaml#L1-L45)
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)

## 核心组件

### Flutter 检查任务

Flutter 任务在 `ubuntu-latest` 上运行，固定使用 Flutter `3.50.2` 稳定通道，并启用缓存。安装 Linux 工具链依赖后依次执行：

1. `flutter pub get`
2. `flutter analyze`
3. `flutter test`

该任务覆盖 Dart 代码的静态分析与单测，但不执行 `flutter build linux`。

**章节来源**
- [.github/workflows/ci.yml:13-32](file://.github/workflows/ci.yml#L13-L32)
- [pubspec.yaml:21-45](file://pubspec.yaml#L21-L45)

### Rust 引擎任务

Rust 任务在 `rust` 工作目录下执行，包含四个步骤：

| 步骤 | 命令 | 作用 |
|---|---|---|
| 格式化检查 | `cargo fmt --all -- --check` | 禁止未格式化代码进入分支 |
| 静态检查 | `cargo clippy --all-targets -- -D warnings` | 将警告视为错误 |
| 单元测试 | `cargo test --all-targets` | 运行 Rust 侧测试 |
| 许可证与依赖检查 | `cargo deny check` | 检查依赖许可证与潜在风险 |

Rust 包名称为 `rust_lib_freeidea`，编译类型为 `cdylib` 与 `staticlib`，依赖 `flutter_rust_bridge = "=2.13.0"`、`tokio`、`thiserror` 与 `ropey`。

**章节来源**
- [.github/workflows/ci.yml:34-57](file://.github/workflows/ci.yml#L34-L57)
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)

### flutter_rust_bridge 生成物同步任务

该任务负责保证手写 API 与生成绑定一致。流程如下：

1. 检出代码。
2. 安装 Rust toolchain 与 Flutter SDK。
3. 安装 Linux 桌面构建依赖。
4. 执行 `flutter pub get`。
5. 安装指定版本 `flutter_rust_bridge_codegen 2.13.0`。
6. 执行 `flutter_rust_bridge_codegen generate`。
7. 用 `git diff --quiet` 检查 `rust/src/frb_generated.rs` 与 `lib/src/rust` 是否发生变化；如有差异则失败。

这一步落实了“修改 `rust/src/api/**` 必须重新生成 codegen 并提交生成物”的硬性约定。

**章节来源**
- [.github/workflows/ci.yml:59-84](file://.github/workflows/ci.yml#L59-L84)
- [lib/src/rust/frb_generated.dart:1-44](file://lib/src/rust/frb_generated.dart#L1-L44)

## 架构总览

下图展示 CI 任务与 Dart、Rust 两侧关键文件的对应关系。

```mermaid
graph TB
subgraph "GitHub Actions"
JobFlutter["Flutter 任务"]
JobRust["Rust 任务"]
JobFRB["frb-codegen-sync 任务"]
end
subgraph "Dart 侧"
Main["lib/main.dart"]
Bootstrap["lib/app/bootstrap.dart"]
App["lib/app/freeidea_app.dart"]
ProjectTree["lib/project/file_tree_widget.dart"]
ProjectState["lib/project/file_node.dart"]
FsService["lib/services/fs_service.dart"]
ProjectService["lib/services/project_service.dart"]
EditorArea["lib/editor/editor_area.dart"]
FrbGenerated["lib/src/rust/frb_generated.dart"]
end
subgraph "Rust 侧"
CargoToml["rust/Cargo.toml"]
end
JobFlutter --> Main
JobFlutter --> Bootstrap
JobFlutter --> App
JobFlutter --> ProjectTree
JobFlutter --> ProjectState
JobFlutter --> FsService
JobFlutter --> ProjectService
JobFlutter --> EditorArea
JobRust --> CargoToml
JobFRB --> FrbGenerated
Bootstrap --> FrbGenerated
```

**图表来源**
- [.github/workflows/ci.yml:12-84](file://.github/workflows/ci.yml#L12-L84)
- [lib/main.dart:1-8](file://lib/main.dart#L1-L8)
- [lib/app/bootstrap.dart:16-20](file://lib/app/bootstrap.dart#L16-L20)
- [lib/app/freeidea_app.dart:10-22](file://lib/app/freeidea_app.dart#L10-L22)
- [lib/project/file_tree_widget.dart:1-39](file://lib/project/file_tree_widget.dart#L1-L39)
- [lib/project/file_node.dart:1-19](file://lib/project/file_node.dart#L1-L19)
- [lib/services/fs_service.dart:1-55](file://lib/services/fs_service.dart#L1-L55)
- [lib/services/project_service.dart:1-26](file://lib/services/project_service.dart#L1-L26)
- [lib/editor/editor_area.dart:1-59](file://lib/editor/editor_area.dart#L1-L59)
- [lib/src/rust/frb_generated.dart:19-44](file://lib/src/rust/frb_generated.dart#L19-L44)
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)

## 详细组件分析

### 应用启动与 Rust 初始化顺序

`lib/main.dart` 只保留薄入口，真正初始化顺序在 `lib/app/bootstrap.dart` 中完成：

1. 确保 `WidgetsFlutterBinding` 已初始化。
2. 调用 `RustLib.init()`，加载 flutter_rust_bridge 所需的 cdylib 并注册 isolate。
3. 用 `ProviderScope` 包裹 `FreeideaApp`，注入 Riverpod 服务图。

`lib/src/rust/frb_generated.dart` 中的 `RustLib` 是自动生成的 FFI 入口，提供 `init` 与 `initMock` 方法。

```mermaid
sequenceDiagram
participant Entry as "lib/main.dart"
participant Bootstrap as "lib/app/bootstrap.dart"
participant FRB as "lib/src/rust/frb_generated.dart"
participant App as "lib/app/freeidea_app.dart"
Entry->>Bootstrap : bootstrap()
Bootstrap->>Bootstrap : WidgetsFlutterBinding.ensureInitialized()
Bootstrap->>FRB : RustLib.init()
FRB-->>Bootstrap : 初始化完成
Bootstrap->>App : runApp(ProviderScope(FreeideaApp))
App-->>Bootstrap : MaterialApp 装配完成
```

**图表来源**
- [lib/main.dart:1-8](file://lib/main.dart#L1-L8)
- [lib/app/bootstrap.dart:16-20](file://lib/app/bootstrap.dart#L16-L20)
- [lib/src/rust/frb_generated.dart:19-44](file://lib/src/rust/frb_generated.dart#L19-L44)
- [lib/app/freeidea_app.dart:10-22](file://lib/app/freeidea_app.dart#L10-L22)

**章节来源**
- [lib/main.dart:1-8](file://lib/main.dart#L1-L8)
- [lib/app/bootstrap.dart:1-21](file://lib/app/bootstrap.dart#L1-L21)
- [lib/src/rust/frb_generated.dart:1-44](file://lib/src/rust/frb_generated.dart#L1-L44)

### 文件树懒加载与服务层

文件树渲染由 `lib/project/file_tree_widget.dart` 实现，采用递归渲染方式：顶层 `FileTreeWidget` 绑定项目根路径，内部 `_DirChildren` 根据 `fileTreeProvider(path)` 拉取子节点，展开目录时再递归渲染下一层。

状态管理集中在 Riverpod provider：

- `projectRootProvider`：当前项目根路径，M1 默认来自 `Directory.current.path`。
- `fileTreeProvider`：按目录绝对路径懒加载子项，使用 `FutureProvider.autoDispose.family`，折叠后自动释放内存。
- `dirExpandedProvider`：记录每个目录是否展开。
- `selectedFileProvider`：记录当前选中文件路径。

`lib/services/fs_service.dart` 是对 Rust `api::fs` 的薄包装，统一把原始异常转换为 `FsException`，并提供 `readDir`、`exists`、`readHead` 等方法。

```mermaid
flowchart TD
Start(["用户点击目录"]) --> WatchProvider["watch fileTreeProvider(path)"]
WatchProvider --> Load["FsService.readDir(path)"]
Load --> RustFS["Rust api::fs::read_dir_once"]
RustFS --> Result{"返回结果"}
Result --> |成功| Render["渲染 FileNode 列表"]
Result --> |失败| ShowError["显示 FsException 信息"]
Render --> DirOrFile{"节点类型"}
DirOrFile --> |目录| Expand["更新 dirExpandedProvider"]
DirOrFile --> |文件| Select["更新 selectedFileProvider"]
Expand --> Load
Select --> EditorArea["EditorArea 根据选中路径显示占位内容"]
```

**图表来源**
- [lib/project/file_tree_widget.dart:18-39](file://lib/project/file_tree_widget.dart#L18-L39)
- [lib/project/file_tree_widget.dart:41-101](file://lib/project/file_tree_widget.dart#L41-L101)
- [lib/project/file_tree_widget.dart:103-159](file://lib/project/file_tree_widget.dart#L103-L159)
- [lib/project/file_tree_widget.dart:161-225](file://lib/project/file_tree_widget.dart#L161-L225)
- [lib/services/fs_service.dart:24-55](file://lib/services/fs_service.dart#L24-L55)
- [lib/services/project_service.dart:12-26](file://lib/services/project_service.dart#L12-L26)
- [lib/project/file_node.dart:12-19](file://lib/project/file_node.dart#L12-L19)
- [lib/editor/editor_area.dart:15-59](file://lib/editor/editor_area.dart#L15-L59)

**章节来源**
- [lib/project/file_tree_widget.dart:1-225](file://lib/project/file_tree_widget.dart#L1-L225)
- [lib/services/fs_service.dart:1-55](file://lib/services/fs_service.dart#L1-L55)
- [lib/services/project_service.dart:1-26](file://lib/services/project_service.dart#L1-L26)
- [lib/project/file_node.dart:1-19](file://lib/project/file_node.dart#L1-L19)
- [lib/editor/editor_area.dart:1-121](file://lib/editor/editor_area.dart#L1-L121)

### CI 任务执行时序

```mermaid
sequenceDiagram
participant Git as "Git 事件"
participant Runner as "GitHub Actions Runner"
participant FlutterJob as "Flutter 任务"
participant RustJob as "Rust 任务"
participant FRBJob as "frb-codegen-sync 任务"
Git->>Runner : push / pull_request / workflow_dispatch
Runner->>FlutterJob : 安装 Flutter 3.50.2
FlutterJob->>FlutterJob : flutter pub get
FlutterJob->>FlutterJob : flutter analyze
FlutterJob->>FlutterJob : flutter test
Runner->>RustJob : 安装 rustfmt 与 clippy
RustJob->>RustJob : cargo fmt --check
RustJob->>RustJob : cargo clippy -- -D warnings
RustJob->>RustJob : cargo test
RustJob->>RustJob : cargo deny check
Runner->>FRBJob : 安装 flutter_rust_bridge_codegen 2.13.0
FRBJob->>FRBJob : flutter_rust_bridge_codegen generate
FRBJob->>FRBJob : git diff --quiet 检查生成物
```

**图表来源**
- [.github/workflows/ci.yml:6-84](file://.github/workflows/ci.yml#L6-L84)

**章节来源**
- [.github/workflows/ci.yml:6-84](file://.github/workflows/ci.yml#L6-L84)

## 依赖关系分析

### Flutter 依赖

`pubspec.yaml` 中关键依赖包括：

| 依赖 | 版本 | 用途 |
|---|---|---|
| `re_editor` | `^0.10.0` | 代码编辑器基础框架，M2 全面接入 |
| `highlight` | `^0.7.0` | 暂缓使用，M4 会切换到 Rust tree-sitter |
| `flutter_highlight` | `^0.7.0` | 暂缓使用，同上 |
| `flutter_riverpod` | `^2.5.1` | 服务图、DI、异步 provider |
| `hooks_riverpod` | `^2.5.1` | HookWidget 与 Riverpod 集成 |
| `collection` | `^1.18.0` | 工具集合 |
| `rust_lib_freeidea` | `path: rust_builder` | Rust 引擎包 |
| `flutter_rust_bridge` | `2.13.0` | Dart 与 Rust 之间 FFI 绑定 |

开发依赖包含 `flutter_test`、`flutter_lints` 与 `integration_test`。

**章节来源**
- [pubspec.yaml:21-58](file://pubspec.yaml#L21-L58)

### Rust 依赖

`rust/Cargo.toml` 中关键依赖包括：

| 依赖 | 版本 | 用途 |
|---|---|---|
| `flutter_rust_bridge` | `=2.13.0` | Dart 与 Rust 之间 FFI 绑定 |
| `tokio` | `1` | 运行时，启用 `rt-multi-thread`、`macros`、`sync`、`fs` |
| `thiserror` | `1` | 错误类型定义 |
| `ropey` | `1` | 文本缓冲 |

开发依赖包含 `tempfile`，用于临时文件测试。

**章节来源**
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)

### 生成物一致性约束

`lib/src/rust/frb_generated.dart` 顶部明确标注由 `flutter_rust_bridge` 2.13.0 自动生成，不应手动编辑。CI 中的 `frb-codegen-sync` 任务会在每次推送或 PR 时重新生成绑定，并通过 `git diff` 强制提交者同步生成物。

**章节来源**
- [lib/src/rust/frb_generated.dart:1-44](file://lib/src/rust/frb_generated.dart#L1-L44)
- [.github/workflows/ci.yml:59-84](file://.github/workflows/ci.yml#L59-L84)

## 性能与构建特性

当前 CI 不包含桌面产物构建，原因已在注释中说明：Linux 桌面构建依赖 GTK / WSLg 等原生环境，暂不进 CI。这意味着：

- 构建时间更短。
- 失败面更小。
- 更适合 M1 收尾阶段的快速门禁。

未来若加入桌面构建任务，建议：

1. 单独拆出 `build-linux`、`build-macos`、`build-windows` 任务。
2. 使用缓存加速 Flutter SDK、Rust crate 与系统依赖下载。
3. 将产物上传到 Actions Artifacts 或 Release。
4. 在本地先验证 GTK 环境，再合并到主分支。

**章节来源**
- [.github/workflows/ci.yml:1-4](file://.github/workflows/ci.yml#L1-L4)

## 故障排查指南

### Flutter 任务失败

常见原因包括：

- Flutter SDK 版本不一致。CI 固定使用 `3.50.2`，本地应保持一致。
- `flutter analyze` 报告 lint 错误或未使用的导入。
- `flutter test` 中单测断言失败。
- `pubspec.yaml` 中依赖版本冲突。

建议先在本地执行 `flutter analyze` 与 `flutter test`，确认与 CI 行为一致后再提交。

**章节来源**
- [.github/workflows/ci.yml:13-32](file://.github/workflows/ci.yml#L13-L32)
- [pubspec.yaml:21-58](file://pubspec.yaml#L21-L58)

### Rust 任务失败

常见原因包括：

- 代码未格式化，`cargo fmt --check` 失败。
- Clippy 报告警告，`clippy -- -D warnings` 将警告视为错误。
- 单元测试失败。
- `cargo deny check` 检测到许可证或依赖风险。

建议按顺序修复：先格式化，再处理 Clippy 警告，最后解决测试与依赖问题。

**章节来源**
- [.github/workflows/ci.yml:34-57](file://.github/workflows/ci.yml#L34-L57)
- [rust/Cargo.toml:1-20](file://rust/Cargo.toml#L1-L20)

### frb 生成物不同步

如果 `frb-codegen-sync` 任务失败，说明 `rust/src/api/**` 被修改后没有重新生成绑定。解决方法：

1. 安装 `flutter_rust_bridge_codegen 2.13.0`。
2. 执行 `flutter_rust_bridge_codegen generate`。
3. 提交 `rust/src/frb_generated.rs` 与 `lib/src/rust/**` 的差异。

**章节来源**
- [.github/workflows/ci.yml:59-84](file://.github/workflows/ci.yml#L59-L84)
- [lib/src/rust/frb_generated.dart:1-44](file://lib/src/rust/frb_generated.dart#L1-L44)

## 结论

当前 CI 流水线以最小可用为目标，覆盖 Flutter 与 Rust 两条线的静态检查与单元测试，并通过 `frb-codegen-sync` 任务保证 Dart 与 Rust 之间的 FFI 绑定始终一致。M1 阶段不引入桌面构建任务，以降低 CI 复杂度与失败面。后续可按里程碑逐步补充多平台构建、缓存优化、产物上传与端到端测试，使流水线从“质量门禁”演进为“完整交付管道”。