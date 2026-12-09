---
kind: external_dependency
name: Flutter 3.50+ / Dart 3.14+ 桌面运行时
slug: flutter
category: external_dependency
category_hints:
    - client_constraint
scope:
    - '**'
---

### 项目定位
- 用 Flutter + Rust 仿 IntelliJ IDEA 的桌面代码编辑器，Dart 负责工作台与视图层，Rust 负责 IDE 引擎。

### 平台约束（WSLg）
- 开发环境是 **Windows 11 + WSL2 + WSLg**；`linux/runner/my_application.cc` 有三处非产品代码补丁：
  3. 启用 `GtkHeaderBar` (CSD) — WSLg Weston 不提供 WM 装饰（SSD），没 HeaderBar 时窗口无法拖动/最大化/关闭。
- Web 目标（`flutter run -d chrome` / `-d web-server`）**本项目未适配**：`rust_builder/` 缺少 `web/` 目录且 `Cargo.toml` 未配 wasm target，编译 Rust 那步会失败。

### 构建产物
- Linux：`flutter build linux --debug` → `build/linux/x64/debug/bundle/freeidea`。
- Android/iOS/macOS/Windows Runner 模板已生成，但当前只以 Linux（WSLg）为主要开发目标。

### 验证方式
- `flutter doctor` 确认 Linux toolchain（clang/cmake/ninja/pkg-config/libgtk-3-dev）可用。
- `flutter test`、`flutter analyze`、`cargo test --all-targets` 三件套。
- 参考 README 快速开始章节的命令序列。