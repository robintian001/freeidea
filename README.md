# freeidea

用 **Flutter + Rust** 仿 IntelliJ IDEA 的桌面代码编辑器 / 完整 IDE。

- **Rust = IDE 引擎**：文件系统、文本缓冲、PSI、索引、LSP、VCS、PTY、运行/调试、插件；长生命周期、CPU 密集、跨平台原生能力。
- **Dart = 工作台 + 视图层**：Flutter 组件、动画、事件路由、布局。
- **FFI**：`flutter_rust_bridge 2`（`Stream` + opaque handle），大文本永远不进 FFI 参数，只传 `BufferId`。

当前进度：**M1（骨架落地）已完成** —— 布局解耦 + 文件树真实化。

---

## 顶层目录

```
freeidea/
├─ lib/                     # Dart 源码：UI 层 + 服务层
├─ rust/                    # Rust 源码：IDE 引擎
├─ rust_builder/            # cargokit 插件：负责把 Rust 静态库链到各平台
├─ linux/  macos/  windows/ # 各桌面平台 Runner（原生 C++ / Swift / C#）
├─ android/  ios/  web/     # 移动端 / Web 目标（本项目不主要支持）
├─ test/                    # Dart 单元 / Widget 测试
├─ integration_test/        # 端到端集成冒烟测试
├─ test_driver/             # flutter drive 入口（保留模板）
├─ build/                   # flutter build 输出（gitignore）
├─ .dart_tool/  .runlog/    # Flutter / 本地运行工具产物（gitignore）
├─ .widget_preview/         # Qoder 侧 widget preview 缓存（gitignore）
├─ pubspec.yaml             # Dart 依赖与 Flutter 配置
├─ pubspec.lock
├─ analysis_options.yaml    # Dart 静态分析规则
├─ flutter_rust_bridge.yaml # frb codegen 输入：rust_input: crate::api
├─ freeidea.iml             # IntelliJ IDEA / Android Studio 项目文件
└─ README.md
```

---

## `lib/` — Dart 侧

按"UI 层 / 服务层 / 生成层"三段拆。所有目录树、编辑器、终端、VCS 视图按 IDE 惯例分模块，方便未来每个里程碑独立扩展。

```
lib/
├─ main.dart                # 薄入口：只 runApp + RustLib.init（通过 bootstrap 完成）
│
├─ app/                     # 应用装配 & 全局生命周期
│   ├─ bootstrap.dart       # WidgetsFlutterBinding + RustLib.init + ProviderScope 初始化顺序
│   ├─ freeidea_app.dart    # MaterialApp + 深色主题 + home: IdeaShell
│   └─ diagnostics.dart     # 全局错误 / 日志占位（后续接 Sentry / file logger）
│
├─ workbench/               # 工作台外壳（替换旧 main.dart 里的 IdeaLayout）
│   ├─ idea_shell.dart      # 主 Scaffold：MenuBar/Toolbar/Breadcrumb 顶栏 + 主区分栏 + 终端面板 + 状态栏
│   ├─ menu_bar.dart        # 顶部菜单栏（File/Edit/…/Help），类名 TopMenuBar 避开 Material.MenuBar
│   ├─ toolbar.dart         # 快捷工具栏（Run/Debug/VCS 按钮占位）
│   ├─ breadcrumb.dart      # 面包屑（当前选中文件路径分段）
│   ├─ status_bar.dart      # 底部状态栏：Git 分支 + 编码/缩进/语言
│   ├─ tool_window.dart     # 通用可折叠工具窗口容器（左/右/下三块共用）
│   └─ split_layout.dart    # 可拖拽分隔条：ResizableSplitRow / ResizableSplitCol
│
├─ project/                 # M1 主体：文件树
│   ├─ project_view.dart    # 左侧 Project 工具窗口（ToolWindow 包装 + FileTreeWidget）
│   ├─ file_tree_widget.dart# 递归懒加载 TreeView；节点点击时展开下一层
│   └─ file_node.dart       # Dart 侧模型：re-export frb FileNode + dirExpandedProvider + selectedFileProvider
│
├─ editor/                  # 中央编辑器（M1 只放占位；M2 加 Tab/Buffer）
│   ├─ editor_area.dart     # TabBar + "未打开文件"提示 + 静态 CodeEditorWidget
│   └─ code_editor.dart     # re_editor 0.10 的 CodeEditor 封装（M2 起接 BufferHandle）
│
├─ services/                # Riverpod Provider 图：Rust 引擎的 Dart 侧门面
│   ├─ project_service.dart # projectRootProvider + fileTreeProvider(family, autoDispose)
│   └─ fs_service.dart      # fsServiceProvider：api::fs 的薄包装，异常转 FsException
│
├─ actions/                 # IDE 命令系统骨架（M2 起接菜单项）
│   ├─ action.dart          # 抽象 Action / ActionContext
│   └─ action_registry.dart # ActionFactory + 全局 ActionRegistry
│
└─ src/rust/                # frb codegen 产物（**不要手改**）
    ├─ frb_generated.dart   # RustLib 入口 & 通用绑定
    ├─ frb_generated.io.dart# VM / 桌面 target 实现
    ├─ frb_generated.web.dart# Web target 实现（本项目暂未启用）
    └─ api/
        ├─ fs.dart          # FileNode / readDirOnce / fileExists / readTextHead
        └─ simple.dart      # 模板 init_app / MyGreet
```

### 硬约束

- **Dart 永远不直接读文件**；所有 IO 走 `services/fs_service.dart` 转发到 Rust。
- UI 层订阅 provider 拿状态，不持 `BuildContext` 找 service，方便测试。
- 修改 `rust/src/api/**` 必须重跑 `flutter_rust_bridge_codegen generate` 并把 `lib/src/rust/` 的 diff 一起提交。

---

## `rust/` — Rust 侧

一个 crate：`rust_lib_freeidea`，`crate-type = ["lib", "cdylib", "staticlib"]`，供各平台 Runner 链接。

```
rust/
├─ Cargo.toml               # 依赖：flutter_rust_bridge 2.13 / tokio / thiserror / (dev)tempfile
├─ Cargo.lock
├─ .cargo/config.toml       # 交叉编译链接配置（可选）
└─ src/
    ├─ lib.rs               # pub mod api; mod frb_generated; pub(crate) mod core|buffer|psi|index|lang|vcs|terminal|run|plugin;
    ├─ frb_generated.rs     # frb codegen 产物（**不要手改**）
    │
    ├─ api/                 # ★ 唯一暴露给 FFI 的模块（rust_input: crate::api）
    │   ├─ mod.rs           # pub mod fs; pub mod simple;
    │   ├─ fs.rs            # FileNode / read_dir_once / file_exists / read_text_head + 8 个内联测试
    │   └─ simple.rs        # 模板 init_app / MyGreet（保留）
    │
    ├─ core/                # 私有基础设施，**不进 FFI**
    │   ├─ mod.rs
    │   ├─ paths.rs         # IGNORED 常量（.git/target/build/.dart_tool/...） + is_ignored
    │   └─ error.rs         # IdeError（thiserror），Io / Wrapped { context, reason } / Other
    │
    ├─ buffer/              # M2：文本缓冲 / ropey / BufferHandle / EditOp
    │   └─ mod.rs
    ├─ psi/                 # M4：tree-sitter AST / PSI 种子
    │   └─ mod.rs
    ├─ index/               # M5：全局符号索引（sled / sqlite 二选一）
    │   └─ mod.rs
    ├─ lang/                # M4：语言注册 / grammar 加载 / LSP 客户端抽象
    │   └─ mod.rs
    ├─ vcs/                 # M6：git2 集成 / diff / commit 面板数据源
    │   └─ mod.rs
    ├─ terminal/            # M3：portable-pty + Stream 回推
    │   └─ mod.rs
    ├─ run/                 # M7：DAP 客户端 / RunConfiguration
    │   └─ mod.rs
    └─ plugin/              # M8：WASM / frb 子模块动态加载
        └─ mod.rs
```

M1 只落 `api/fs.rs` + `core/paths.rs` + `core/error.rs`；其他 8 个模块是**空 mod 锚点**，用架构意图占位防止后续目录漂移。

### FFI 边界约定

- **大文本不进参数**：所有编辑走 `BufferId` + `buffer_get_range(start,end)`。
- **长流用 Stream**：终端输出、LSP 通知、索引进度一律 `#[frb(stream_dart_await)]` 桥到 Dart `Stream`。
- **同步 IO 用 `#[frb(sync)]`**：`read_dir_once` / `file_exists` / `read_text_head` 都同步返回。

---

## `linux/` `macos/` `windows/` — 平台 Runner

每个目录都是标准 Flutter 平台工程，含 `CMakeLists.txt` / `*.vcxproj` / Xcode 项目，负责把 `rust_lib_freeidea` 静态库链进宿主可执行文件。

### `linux/runner/my_application.cc` 的 WSLg 环境补丁

三处修改，**不属于产品代码**，仅解决 WSL2 + WSLg 下的启动问题：

1. `fl_dart_project_set_enable_impeller(project, FALSE)` —— 关 Impeller，走 Skia。Impeller OpenGLESSDF 后端在 WSLg vGPU 上有 first-frame 死锁 bug，窗口拿不到首帧就不 map。
2. `gtk_widget_show(window)` 立即调用 + `g_timeout_add(1000, force_show_cb, view)` 兜底 —— 不依赖 `first-frame` 信号。
3. 启用 `GtkHeaderBar` (CSD)：`gtk_window_set_titlebar(window, GTK_WIDGET(header_bar))` —— WSLg Weston 不提供 WM 装饰（SSD），没 HeaderBar 时窗口无法拖动/最大化/关闭。

在原生 Linux / macOS / Windows 桌面环境下这些改动无害，可按需回退。

---

## `test/` `integration_test/` — 测试

```
test/
└─ workbench/
    └─ idea_shell_test.dart   # Widget 冒烟：ProviderScope + 假 FsService 覆盖 provider，验证 workbench 渲染 + 文件树懒加载

integration_test/
└─ simple_test.dart           # 端到端：RustLib.init() 后跑真实 IO，验证 File/Help/TERMINAL/master* 静态文案
```

Rust 侧单元测试直接内联在 `src/**/*.rs` 尾部的 `#[cfg(test)] mod tests`（fs 8 个 + paths 2 个）。

---

## `rust_builder/` — cargokit 插件

`flutter_rust_bridge` 官方推荐的 Rust 集成方式。`pubspec.yaml` 通过 `rust_lib_freeidea: { path: rust_builder }` 引入。里面主要是：

- `cargokit/`：Python + Gradle + CMake 脚本，把 `cargo build` 挂到 `flutter build` 之前
- `lib/`：一个空的 Flutter package，只作为 cargokit 宿主
- 各平台 `.podspec` / `CMakeLists.txt`：把 `librust_lib_freeidea.a` 链进 Runner

**日常开发不需要动这里**；只有升级 cargokit 或加新平台时才改。

---

## 依赖清单

### Dart（见 [pubspec.yaml](pubspec.yaml)）

| 包 | 用途 | 状态 |
|---|---|---|
| `flutter_rust_bridge` 2.13.0 | FFI 桥 | 生产 |
| `flutter_riverpod` ^2.5.1 | 服务图 / DI / 异步 provider | 生产 |
| `hooks_riverpod` ^2.5.1 | HookWidget + Riverpod | 生产 |
| `collection` ^1.18.0 | UnmodifiableListView 等工具 | 生产 |
| `re_editor` ^0.10.0 | 代码编辑器基础框架 | 已引入，M2 全面接入 |
| `material_ui` ^1.1.0 | 早期模板依赖；M1 已切 `package:flutter/material.dart` | 待清理 |
| `highlight` / `flutter_highlight` ^0.7.0 | 视觉高亮 | 暂缓使用，M4 换 tree-sitter |
| `cupertino_icons` | iOS 图标 | 模板 |

### Rust（见 [rust/Cargo.toml](rust/Cargo.toml)）

| crate | 用途 | 状态 |
|---|---|---|
| `flutter_rust_bridge` =2.13.1 | FFI | 生产 |
| `tokio` 1 (rt-multi-thread, macros, sync, fs) | 异步 runtime | M1 已加，为 M2 Stream 铺路 |
| `thiserror` 1 | IDE 统一错误类型 | 生产 |
| `tempfile` 3 (dev) | fs 单测 | 生产 |

**未来里程碑**才拉的重依赖：`ropey` (M2)、`portable-pty` (M3)、`tree-sitter` + grammar (M4)、`tower-lsp` / `lsp-types` (M5)、`git2` (M6)、DAP (M7)。

---

## 里程碑路线

- **M1 ✅** 骨架落地：布局解耦 + 文件树真实化 + Riverpod 服务图
- **M2** 编辑器内核：Tab / `BufferHandle` / `ropey` / 撤销栈 / `highlight` 包
- **M3** 终端：`portable-pty` + `xterm.dart` + Stream 桥接
- **M4** PSI：`tree-sitter` + Dart `CustomPainter` 画高亮 layer
- **M5** LSP 客户端：多语言 server / 重构动作走 `rename`
- **M6** VCS：`git2` + diff 视图 + commit 面板
- **M7** Run/Debug：DAP + RunConfiguration
- **M8** 插件系统：WASM 或 frb 子模块动态加载

---

## 快速开始

```bash
# 1. Dart 依赖
flutter pub get

# 2. 改过 rust/src/api/** 时重新生成绑定
flutter_rust_bridge_codegen generate

# 3. Rust 单测
cd rust && cargo test --all-targets && cd ..

# 4. Dart / Widget 测试
flutter test

# 5. 静态分析
flutter analyze

# 6. 构建 Linux 桌面产物（WSLg 环境记得先关代理）
export NO_PROXY=127.0.0.1,localhost,::1,0.0.0.0
flutter build linux --debug
```

WSLg 环境跑 `flutter run -d linux` 需先设置 `NO_PROXY`，否则 VM Service WebSocket 会被系统 HTTP 代理劫走（返回 504）。

---

## 环境要求

- Flutter 3.50+ / Dart 3.14+
- Rust stable（推荐 1.75+）
- Linux 构建：`clang`、`cmake`、`ninja`、`pkg-config`、`libgtk-3-dev`
- macOS 构建：Xcode 15+
- Windows 构建：Visual Studio 2022 Build Tools + LLVM/clang

M3 起会拉进 `-sys` crate（portable-pty / tree-sitter 等），必须保证 `clang` 与 `pkg-config` 可用。
