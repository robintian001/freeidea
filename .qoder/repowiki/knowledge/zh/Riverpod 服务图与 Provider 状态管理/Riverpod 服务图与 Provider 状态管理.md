---
kind: external_dependency
name: Riverpod 服务图与 Provider 状态管理
slug: riverpod
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### 集成点
- `lib/app/bootstrap.dart` 负责 `WidgetsFlutterBinding` + `RustLib.init` + `ProviderScope` 初始化顺序。
- `lib/services/fs_service.dart` 暴露 `fsServiceProvider`（薄包装 `api::fs`，异常转 `FsException`）。
- `lib/project/file_node.dart` 提供 `dirExpandedProvider`、`selectedFileProvider`。

### 使用约定
- UI 层订阅 provider 拿状态，不持 `BuildContext` 找 service，方便测试。
- 测试用 `_FakeFsService extends FsService` + `ProviderScope.overrideWithValue` 完全绕开 Rust FFI（见 `test/workbench/idea_shell_test.dart`）。
- 注意 `Notifier` 类型推导失败时需改用 `StateProvider`（M1 期间已修正过）。

### 迁移说明
- M1 刻意选择 `package:flutter/material.dart`，`material_ui` 仅作为过渡依赖待清理。