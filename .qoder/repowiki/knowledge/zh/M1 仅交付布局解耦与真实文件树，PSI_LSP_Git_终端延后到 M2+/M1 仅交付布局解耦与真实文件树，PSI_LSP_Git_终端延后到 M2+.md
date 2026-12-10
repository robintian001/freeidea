---
kind: design
name: M1 仅交付布局解耦与真实文件树，PSI/LSP/Git/终端延后到 M2+
source: session
category: adr
---

# M1 仅交付布局解耦与真实文件树，PSI/LSP/Git/终端延后到 M2+

_来源：69bf372 → bd0f118 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
M1 的目标是把 main.dart 249 行硬编码拆分到 workbench/project/editor 三个模块，并把死代码 api.rs 补进 mod 升级为懒加载目录树 API。计划明确列出不做 tab/高亮/PSI/LSP/Git/Terminal。

## 决策驱动
- 控制首里程碑范围，先打通 Rust-Dart 骨架与文件树真实化
- 不主动引入 xterm.dart/git2/tree-sitter/rust-analyzer 等重量库
- 为后续里程碑保留空 mod.rs 作为架构锚点

## 备选方案
- **M1 一次性实现 PSI + LSP + Git + 终端** — 优点：功能完整；缺点：引入大量重量依赖，构建复杂度高，超出 M1 目标
- **M1 只做布局解耦 + 真实文件树 + Riverpod 骨架，其余留空 mod** — 优点：边界清晰、可测试、依赖可控；rust/src/buffer/psi/index/lang/vcs/terminal/run/plugin 以空 mod.rs 占位

## 决策
M1 只交付 workbench/project/editor 模块拆分、Riverpod 骨架、Rust api/fs.rs 懒加载 read_dir_once 与忽略规则；buffer/psi/index/lang/vcs/terminal/run/plugin 仅创建空 mod.rs 作为架构锚点，tab/高亮/PSI/LSP/Git/Terminal 全部推迟到 M2+。

## 影响
pubspec.yaml 中 highlight/flutter_highlight/re_editor 标注暂缓使用（M2 起用 highlight 做视觉高亮，M4 被 tree-sitter 替代）；Cargo.toml 新增 tokio 与 thiserror，但保持 flutter_rust_bridge 锁定 2.13.1 不升级。