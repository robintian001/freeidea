---
kind: design
name: FFI 边界：文件树懒加载 + 文本缓冲以 BufferId 传递
source: session
category: adr
---

# FFI 边界：文件树懒加载 + 文本缓冲以 BufferId 传递

_来源：f1f197b → 69bf372 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
原 `list_files` 是递归返回整棵树，在大项目上会卡 IO；同时编辑器未来需要处理大文本，直接跨 FFI 传 `Vec<u8>` 会带来拷贝开销与大小限制。

## 决策驱动
- 避免大项目 IO 卡顿
- 禁止大文本跨 FFI 拷贝
- 长流用 Stream 回抛

## 备选方案
- **read_dir_once 单层 + Dart 按需展开（选定）** — 优点：不递归，避免大项目卡 IO；Dart 侧节点展开时再调；缺点：Dart 侧需维护展开状态
- **一次性递归返回整棵树** _（已否决）_ — 优点：调用方简单；缺点：大项目 IO 阻塞，不符合硬约束
- **FFI 直接传文本字节** _（已否决）_ — 优点：接口简单；缺点：违反「Rust 永远不持有超过 100KB 的 Vec<u8」硬约束

## 决策
Rust 端 `api/fs.rs` 提供 `read_dir_once(path)` 返回单层 `Vec<FileNode>`，Dart 侧 `file_tree_widget.dart` 在节点点击时展开下一层；文本缓冲预留 `buffer_open` / `buffer_get_range` / `buffer_edit` / `buffer_watch`，统一以 `BufferId` 作为句柄。

## 影响
`api/mod.rs` 只 export `fs` 与 `simple`；`core/paths.rs` 集中处理 `.git`/`target`/`.dart_tool` 等忽略规则；长流（终端输出、LSP 通知、索引进度）使用 `#[frb(stream_dart_await)]` 或 `StreamSink` 桥到 Dart `Stream`。