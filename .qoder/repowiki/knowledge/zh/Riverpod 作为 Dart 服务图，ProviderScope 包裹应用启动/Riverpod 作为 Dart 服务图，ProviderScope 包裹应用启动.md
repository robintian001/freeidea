---
kind: design
name: Riverpod 作为 Dart 服务图，ProviderScope 包裹应用启动
source: session
category: adr
---

# Riverpod 作为 Dart 服务图，ProviderScope 包裹应用启动

_来源：69bf372 → bd0f118 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
M1 需要把 fs_service、projectRootProvider、fileTreeProvider 等服务从 main.dart 散落的初始化逻辑中抽离，并为后续 openEditorsProvider、editorBufferProvider、lspClientProvider 预留扩展点。

## 决策驱动
- 天然的异步/流式 provider 与 frb 2 的 Stream 契合
- 无需 BuildContext 即可获取 service，方便测试
- 支持 overrideWithValue 做集成测试

## 备选方案
- **Riverpod 2.x (flutter_riverpod + hooks_riverpod)** — 优点：异步/流式 provider 与 frb Stream 契合；无需 BuildContext；支持 overrideWithValue 集成测试
- **手动 Service Locator 或全局单例** — 优点：零依赖；缺点：测试困难；找不到 service 时容易在运行时崩溃

## 决策
引入 flutter_riverpod 2.5.1 与 hooks_riverpod 2.5.1，在 bootstrap.dart 中加 ProviderScope，M1 落地 projectRootProvider 与 fileTreeProvider，fs_service.dart 作为 Rust api::fs 的薄包装（错误转 FsException）。

## 影响
services/ 目录承载 Riverpod Provider 图；测试侧可通过 overrideWithValue 注入假文件树验证 IdeaShell/FileTreeWidget 渲染。