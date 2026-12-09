---
kind: external_dependency
name: GTK 3 + X11 后端（Linux 桌面 Runner）
slug: gtk3-x11-linux
category: external_dependency
category_hints:
    - client_constraint
scope:
    - '**'
---

### 集成点
- Linux Runner 由 Flutter 模板生成，`linux/runner/my_application.cc` 被修改以适配 WSLg。
- 构建依赖 `clang`、`cmake`、`ninja`、`pkg-config`、`libgtk-3-dev`（README 环境要求列出）。

### WSLg 相关约束
- 默认 GTK 可能走 Wayland 后端，WSLg 上需要显式 `GDK_BACKEND=x11` 才稳。
- 默认使用 WM 提供的服务器端装饰（SSD），WSLg Weston 不出装饰，必须启用 `GtkHeaderBar` (CSD) 才能拖动/最大化/关闭。
- `LIBGL_ALWAYS_SOFTWARE=1`、`WEBKIT_DISABLE_COMPOSITING_MODE=1`、`WLR_RENDERER_ALLOW_SOFTWARE=1` 是 WSLg 下软件渲染的常用环境变量组合。

### 注意事项
- 这些改动不属于产品代码，仅在 WSL2 + WSLg 场景生效，原生 Linux/macOS/Windows 桌面环境下无害可按需回退。