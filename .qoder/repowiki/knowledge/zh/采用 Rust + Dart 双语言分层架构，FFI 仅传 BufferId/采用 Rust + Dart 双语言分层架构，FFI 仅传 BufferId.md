---
kind: design
name: 采用 Rust + Dart 双语言分层架构，FFI 仅传 BufferId
source: session
category: adr
---

# 采用 Rust + Dart 双语言分层架构，FFI 仅传 BufferId

_来源：f1f197b → 69bf372 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
FreeIDEA 目标是完整 IDE（PSI、全局索引、LSP、运行调试、插件），需要长生命周期与 CPU 密集的原生能力，同时保留 Flutter 的 UI 与动画。若把全部逻辑放在 Dart，无法利用原生性能；若全用 Rust，则 UI 开发效率低。因此必须划分清晰的两层边界。

## 决策驱动
- CPU 密集/长生命周期任务交给 Rust
- UI 与事件路由留在 Flutter
- 大文本不能跨 FFI 拷贝

## 备选方案
- **Rust 引擎 + Dart 工作台（选定）** — 优点：Rust 承担 IO、索引、PSI、终端等重活；Dart 专注布局、动画、Riverpod 服务图；通过 flutter_rust_bridge 2 的 Stream 与 opaque handle 交互；缺点：需维护 FFI 契约与 codegen 生成文件
- **纯 Dart 实现** _（已否决）_ — 优点：无 FFI 复杂度；缺点：无法承载 PSI、全局索引、LSP、终端等重量级功能
- **纯 Rust 实现 UI** _（已否决）_ — 优点：单一语言；缺点：失去 Flutter 生态与动画能力，UI 开发成本高

## 决策
确立 Rust = IDE 引擎（tokio runtime）、Dart = 工作台 + 视图层的分层；FFI 只暴露 `api/` 下的模块，私有实现放 `crate::core`；大文本一律走 `BufferId` + `get_range(start,end)`，不跨 FFI 传递 `Vec<u8>`。

## 影响
所有 IO 必须经 Rust；Dart 侧通过 `fs_service.dart` 包装错误为 `FsException`；frb 生成文件纳入 git，修改 `rust/src/api/**` 必须重跑 codegen 并一起提交。