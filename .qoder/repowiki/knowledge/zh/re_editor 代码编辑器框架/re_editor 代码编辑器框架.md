---
kind: external_dependency
name: re_editor 代码编辑器框架
slug: re-editor
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### 集成点

### 版本兼容性要点
- `Colors` 不能从 `package:material_ui` 导入（它只 re-export `flutter/widgets.dart`），需用 `package:flutter/material.dart`。

### 高亮现状
- `highlight` / `flutter_highlight` 已引入但**暂缓使用**，M4 将切换到 Rust tree-sitter；`_highlightedText` 字段写而不读，已被清理并保留 TODO 注释。