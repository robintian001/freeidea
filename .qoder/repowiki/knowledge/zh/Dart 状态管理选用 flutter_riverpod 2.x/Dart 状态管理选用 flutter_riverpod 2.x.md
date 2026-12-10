---
kind: design
name: Dart 状态管理选用 flutter_riverpod 2.x
source: session
category: adr
---

# Dart 状态管理选用 flutter_riverpod 2.x

_来源：f1f197b → 69bf372 提交周期内记录的编码计划——内容为规划时意图，实现可能滞后或有出入。_

**状态：** accepted

## 背景
M1 需要将 `main.dart` 中的硬编码拆分到 workbench/project/editor 三个模块，并引入服务图来管理项目根路径与目录树缓存。需要一个能天然表达异步与流式数据、且方便测试的 Provider 方案。

## 决策驱动
- 与 frb 2 的 Stream 契合
- 无需 BuildContext 即可取 service
- 支持 overrideWithValue 做集成测试

## 备选方案
- **flutter_riverpod 2.x（选定）** — 优点：天然异步/流式 provider，与 frb Stream 契合；无需 BuildContext；支持 overrideWithValue 做集成测试；缺点：引入额外依赖
- **Provider / ChangeNotifier 手写** _（已否决）_ — 优点：零依赖；缺点：异步与流式需自行封装，测试更繁琐
- **GetX / Bloc** _（已否决）_ — 优点：生态成熟；缺点：与 frb Stream 的契合度不如 Riverpod，且增加团队学习成本

## 决策
采用 flutter_riverpod 2.x + hooks_riverpod，在 `bootstrap.dart` 中注入 `ProviderScope`，M1 落地 `projectRootProvider` 与 `fileTreeProvider`（`FutureProvider.autoDispose.family`）。

## 影响
后续 M2/M4 的 openEditors、editorBuffer、lspClient provider 可沿用同一拓扑；集成测试可通过 `overrideWithValue` 注入假文件树。