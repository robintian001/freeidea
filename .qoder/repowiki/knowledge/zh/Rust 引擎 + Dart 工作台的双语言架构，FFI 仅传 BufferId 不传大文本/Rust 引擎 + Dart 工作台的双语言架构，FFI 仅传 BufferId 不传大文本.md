---
kind: design
name: Rust 引擎 + Dart 工作台的双语言架构，FFI 仅传 BufferId 不传大文本
source: session
category: adr
---

# Rust 引擎 + Dart 工作台的双语言架构，FFI 仅传 BufferId 不传大文本

_来源：69bf372 → bd0f118 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
FreeIDE 需要同时满足 IDE 引擎的长生命周期、CPU 密集与跨平台原生能力（文件 IO、索引、PSI）以及 Flutter 工作台的高性能 UI。M1 必须把 main.dart 的硬编码拆分为 workbench/project/editor 模块并让文件树真正读取磁盘。

## 决策驱动
- CPU 密集与长生命周期任务交给 Rust
- UI 与动画由 Flutter 负责
- 避免 FFI 拷贝大文本造成性能与内存压力

## 备选方案
- **纯 Dart 实现 IDE 引擎** — 优点：单一语言、无 FFI 复杂度；缺点：无法利用 tokio 异步 IO 与跨平台原生能力；大文本在 Dart 中难以高效处理
- **Rust + Dart 通过 flutter_rust_bridge Stream + opaque handle 交互，文本走 BufferId** — 优点：Rust 承担 IO 与 CPU 密集；Dart 专注 UI；BufferId 避免 FFI 传大文本；Stream 天然对接 Riverpod 流式 provider

## 决策
采用 Rust = IDE 引擎（tokio runtime）、Dart = 工作台 + 视图层（Flutter），两侧通过 flutter_rust_bridge 2 的 Stream 与 opaque handle 交互，大文本一律走 BufferId + get_range(start,end)，绝不直接传 Vec<u8> 过 FFI。

## 影响
FFI 边界成为关键契约：所有 IO 必须经 Rust，事件回抛用 ChangeNotifier / Stream 双通道。frb 生成文件（frb_generated.dart 及其 .io.dart/.web.dart 分片）纳入 git，约定修改 rust/src/api/** 必须重跑 codegen 并一起提交。