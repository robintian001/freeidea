# ProjectView 组件

<cite>
**本文引用的文件**
- [lib/project/project_view.dart](file://lib/project/project_view.dart)
- [lib/workbench/tool_window.dart](file://lib/workbench/tool_window.dart)
- [lib/services/project_service.dart](file://lib/services/project_service.dart)
- [lib/project/file_tree_widget.dart](file://lib/project/file_tree_widget.dart)
- [lib/workbench/idea_shell.dart](file://lib/workbench/idea_shell.dart)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能考量](#性能考量)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录](#附录)

## 简介
ProjectView 是左侧工具窗口，负责展示当前项目的根路径与标题，并承载文件树。它通过 ConsumerWidget 模式监听项目根路径状态变化，使用通用 ToolWindow 容器统一头部样式，并在内部渲染 FileTreeWidget 以懒加载显示目录内容。该组件同时承担未来扩展为通用 ToolWindow 的规划职责。

## 项目结构
ProjectView 位于 lib/project 下，作为左侧面板入口；ToolWindow 位于 lib/workbench 下，提供统一的工具窗口外壳；项目根路径由 services 层 provider 提供；文件树逻辑在 lib/project/file_tree_widget.dart 中实现；IdeaShell 将 ProjectView 嵌入主工作区布局。

```mermaid
graph TB
IdeaShell["IdeaShell<br/>主壳布局"] --> ProjectView["ProjectView<br/>左侧工具窗口"]
ProjectView --> ToolWindow["ToolWindow<br/>通用工具窗口外壳"]
ProjectView --> FileTree["FileTreeWidget<br/>递归文件树"]
ProjectView --> Provider["projectRootProvider<br/>项目根路径状态"]
FileTree --> Provider
```

**图表来源**
- [lib/workbench/idea_shell.dart:45-55](file://lib/workbench/idea_shell.dart#L45-L55)
- [lib/project/project_view.dart:13-44](file://lib/project/project_view.dart#L13-L44)
- [lib/workbench/tool_window.dart:6-68](file://lib/workbench/tool_window.dart#L6-L68)
- [lib/project/file_tree_widget.dart:17-38](file://lib/project/file_tree_widget.dart#L17-L38)
- [lib/services/project_service.dart:12-14](file://lib/services/project_service.dart#L12-L14)

**章节来源**
- [lib/workbench/idea_shell.dart:45-55](file://lib/workbench/idea_shell.dart#L45-L55)
- [lib/project/project_view.dart:1-56](file://lib/project/project_view.dart#L1-L56)
- [lib/workbench/tool_window.dart:1-68](file://lib/workbench/tool_window.dart#L1-L68)
- [lib/project/file_tree_widget.dart:1-224](file://lib/project/file_tree_widget.dart#L1-L224)
- [lib/services/project_service.dart:1-26](file://lib/services/project_service.dart#L1-L26)

## 核心组件
- ProjectView：ConsumerWidget，监听 projectRootProvider，计算根目录名，组合 ToolWindow 与 FileTreeWidget。
- ToolWindow：通用工具窗口容器，固定高度 header（title + subtitle + 可选关闭按钮），下方 body 区域。
- projectRootProvider：StateProvider<String>，初始值为 Directory.current.path，用于驱动 UI 更新。
- FileTreeWidget：ConsumerWidget，基于 fileTreeProvider 懒加载目录节点，支持展开/折叠与选中高亮。

**章节来源**
- [lib/project/project_view.dart:13-44](file://lib/project/project_view.dart#L13-L44)
- [lib/workbench/tool_window.dart:6-68](file://lib/workbench/tool_window.dart#L6-L68)
- [lib/services/project_service.dart:12-14](file://lib/services/project_service.dart#L12-L14)
- [lib/project/file_tree_widget.dart:17-38](file://lib/project/file_tree_widget.dart#L17-L38)

## 架构总览
ProjectView 作为左侧面板，通过 Riverpod 的状态管理订阅项目根路径；ToolWindow 提供统一头部样式；FileTreeWidget 负责递归渲染目录树，并通过 FutureProvider.family 按需拉取子项。整体数据流从 provider 到 UI，交互事件回写 provider 或触发异步读取。

```mermaid
sequenceDiagram
participant Shell as "IdeaShell"
participant PV as "ProjectView"
participant TW as "ToolWindow"
participant FT as "FileTreeWidget"
participant PR as "projectRootProvider"
Shell->>PV : 构建左侧面板
PV->>PR : ref.watch(projectRootProvider)
PR-->>PV : 返回当前项目根路径
PV->>PV : _basename(root) 计算根目录名
PV->>TW : 传入 title="Project", subtitle=rootName, child=FT
TW-->>PV : 渲染头部与 body
PV->>FT : 渲染文件树
FT->>PR : 再次 watch root默认
FT-->>Shell : 显示目录树
```

**图表来源**
- [lib/workbench/idea_shell.dart:45-55](file://lib/workbench/idea_shell.dart#L45-L55)
- [lib/project/project_view.dart:17-44](file://lib/project/project_view.dart#L17-L44)
- [lib/workbench/tool_window.dart:20-66](file://lib/workbench/tool_window.dart#L20-L66)
- [lib/project/file_tree_widget.dart:28-38](file://lib/project/file_tree_widget.dart#L28-L38)
- [lib/services/project_service.dart:12-14](file://lib/services/project_service.dart#L12-L14)

## 详细组件分析

### ProjectView 组件
- 角色：左侧工具窗口的业务视图，组合 ToolWindow 与 FileTreeWidget。
- 状态监听：通过 ref.watch(projectRootProvider) 获取当前项目根路径。
- 路径处理：_basename 方法去除尾部分隔符后，分别查找 '/' 和 '\' 的最后出现位置，选择更靠后的索引进行截取，从而兼容不同操作系统的路径分隔符。
- 构建流程：
  - 计算 rootName = _basename(root)。
  - 创建 ToolWindow，设置 title 为 "Project"，subtitle 为 rootName。
  - 在 ToolWindow 的 child 中，使用深色背景 Container 包裹 Column，顶部显示 rootName 文本，底部 Expanded 放置 FileTreeWidget。
- 样式配置：
  - 背景色：深灰 #2B2B2B。
  - 根名称文本：白色半透、加粗、字号 13。
  - 内边距：上左 8、右 8、下 4。

```mermaid
flowchart TD
Start(["进入 build"]) --> WatchRoot["ref.watch(projectRootProvider)"]
WatchRoot --> Basename["_basename(root) 计算根目录名"]
Basename --> BuildTW["构建 ToolWindow(title='Project', subtitle=rootName)"]
BuildTW --> Body["Body: 深色背景 Container + Column"]
Body --> HeaderText["显示 rootName 文本"]
Body --> Tree["Expanded(FileTreeWidget)"]
Tree --> End(["完成渲染"])
```

**图表来源**
- [lib/project/project_view.dart:17-44](file://lib/project/project_view.dart#L17-L44)
- [lib/project/project_view.dart:46-54](file://lib/project/project_view.dart#L46-L54)

**章节来源**
- [lib/project/project_view.dart:1-56](file://lib/project/project_view.dart#L1-L56)

### ToolWindow 通用容器
- 角色：统一工具窗口外壳，包含固定高度 header 与可伸缩 body。
- 属性：
  - title：必填，显示为大写标题。
  - subtitle：可选，显示副标题（如项目根目录名）。
  - child：body 内容。
  - onClose：可选回调，点击关闭图标时触发。
- 布局：
  - header 高度 28，背景 #313335，水平 padding 8。
  - Row 排列：标题文本、可选副标题（Expanded 自适应）、可选关闭图标。
  - body 使用 Expanded 填充剩余空间。

```mermaid
classDiagram
class ToolWindow {
+String title
+String? subtitle
+Widget child
+VoidCallback? onClose
+build(context) Widget
}
```

**图表来源**
- [lib/workbench/tool_window.dart:6-68](file://lib/workbench/tool_window.dart#L6-L68)

**章节来源**
- [lib/workbench/tool_window.dart:1-68](file://lib/workbench/tool_window.dart#L1-L68)

### 项目根路径提供者 projectRootProvider
- 类型：StateProvider<String>。
- 初始值：Directory.current.path。
- 用途：被 ProjectView 与 FileTreeWidget 监听，驱动 UI 刷新。
- 扩展点：M3 起将从 settings 读取并提供 setRoot 修改能力。

**章节来源**
- [lib/services/project_service.dart:1-26](file://lib/services/project_service.dart#L1-L26)

### 文件树 FileTreeWidget
- 角色：递归渲染目录树，懒加载子项。
- 状态：
  - 顶层使用 projectRootProvider 作为根路径。
  - 每个目录节点通过 fileTreeProvider(path) 异步拉取子项。
  - 目录展开状态由 dirExpandedProvider 管理。
- 交互：
  - 目录点击切换展开/折叠。
  - 文件点击写入 selectedFileProvider 高亮。
- 样式：
  - 缩进按层级 indentPerLevel 像素。
  - 文件图标根据扩展名映射。

**章节来源**
- [lib/project/file_tree_widget.dart:1-224](file://lib/project/file_tree_widget.dart#L1-L224)

### 集成方式与构建流程
- IdeaShell 将 ProjectView 放入 ResizableSplitRow 的 left 区域，右侧为 EditorArea。
- ProjectView 通过 ToolWindow 统一头部，内部渲染 FileTreeWidget。
- 数据流：provider -> ProjectView -> ToolWindow -> FileTreeWidget。

```mermaid
sequenceDiagram
participant Shell as "IdeaShell"
participant Split as "ResizableSplitRow"
participant PV as "ProjectView"
participant TW as "ToolWindow"
participant FT as "FileTreeWidget"
Shell->>Split : 构建左右分栏
Split->>PV : 左侧面板
PV->>TW : 传入标题与副标题
TW->>FT : 渲染文件树
FT-->>Shell : 显示目录树
```

**图表来源**
- [lib/workbench/idea_shell.dart:45-55](file://lib/workbench/idea_shell.dart#L45-L55)
- [lib/project/project_view.dart:17-44](file://lib/project/project_view.dart#L17-L44)
- [lib/workbench/tool_window.dart:20-66](file://lib/workbench/tool_window.dart#L20-L66)
- [lib/project/file_tree_widget.dart:28-38](file://lib/project/file_tree_widget.dart#L28-L38)

**章节来源**
- [lib/workbench/idea_shell.dart:1-55](file://lib/workbench/idea_shell.dart#L1-L55)

## 依赖关系分析
- ProjectView 依赖：
  - projectRootProvider：提供项目根路径。
  - ToolWindow：通用工具窗口外壳。
  - FileTreeWidget：文件树渲染。
- ToolWindow 依赖：
  - Flutter Material 组件库。
- FileTreeWidget 依赖：
  - projectRootProvider（默认根路径）。
  - fileTreeProvider（懒加载目录）。
  - dirExpandedProvider（目录展开状态）。
  - selectedFileProvider（选中文件高亮）。

```mermaid
graph LR
PV["ProjectView"] --> PR["projectRootProvider"]
PV --> TW["ToolWindow"]
PV --> FT["FileTreeWidget"]
FT --> PR
FT --> FTP["fileTreeProvider"]
FT --> DEP["dirExpandedProvider / selectedFileProvider"]
```

**图表来源**
- [lib/project/project_view.dart:17-44](file://lib/project/project_view.dart#L17-L44)
- [lib/project/file_tree_widget.dart:28-38](file://lib/project/file_tree_widget.dart#L28-L38)
- [lib/services/project_service.dart:12-25](file://lib/services/project_service.dart#L12-L25)

**章节来源**
- [lib/project/project_view.dart:1-56](file://lib/project/project_view.dart#L1-L56)
- [lib/project/file_tree_widget.dart:1-224](file://lib/project/file_tree_widget.dart#L1-L224)
- [lib/services/project_service.dart:1-26](file://lib/services/project_service.dart#L1-L26)

## 性能考量
- 懒加载：fileTreeProvider 使用 FutureProvider.autoDispose.family，按目录路径缓存结果，折叠后自动释放，避免大项目内存占用。
- 虚拟列表：当前 M1 未做虚拟化，后续 M4 计划替换为 SliverList + 平坦化模型以提升滚动性能。
- 状态粒度：ConsumerWidget 仅监听必要 provider，减少不必要的重建。

[本节为通用指导，不直接分析具体文件]

## 故障排查指南
- 根路径为空或异常：
  - 检查 projectRootProvider 初始值是否为有效路径。
  - 确认运行环境 Directory.current 是否指向预期目录。
- 路径分隔符问题：
  - _basename 已兼容 '/' 与 '\'，若仍出现截断错误，请确保传入路径无多余尾部分隔符或格式不一致。
- 文件树不显示：
  - 确认 fileTreeProvider 成功读取目录，查看 error 分支是否输出错误信息。
  - 检查 dirExpandedProvider 是否处于展开状态。

**章节来源**
- [lib/project/project_view.dart:46-54](file://lib/project/project_view.dart#L46-L54)
- [lib/project/file_tree_widget.dart:51-99](file://lib/project/file_tree_widget.dart#L51-L99)
- [lib/services/project_service.dart:12-25](file://lib/services/project_service.dart#L12-L25)

## 结论
ProjectView 通过 ConsumerWidget 模式与 Riverpod 状态管理紧密集成，结合通用 ToolWindow 容器，实现了左侧工具窗口的统一外观与行为。_basename 方法提供了跨平台路径处理能力，FileTreeWidget 则负责懒加载与交互。未来可扩展为通用 ToolWindow 组件，复用至 Terminal、Structure 等面板，提升代码复用性与一致性。

[本节为总结性内容，不直接分析具体文件]

## 附录
- 关键代码路径参考：
  - ProjectView 构建与 _basename 实现：[lib/project/project_view.dart:17-54](file://lib/project/project_view.dart#L17-L54)
  - ToolWindow 容器定义：[lib/workbench/tool_window.dart:6-68](file://lib/workbench/tool_window.dart#L6-L68)
  - projectRootProvider 定义：[lib/services/project_service.dart:12-14](file://lib/services/project_service.dart#L12-L14)
  - FileTreeWidget 懒加载与交互：[lib/project/file_tree_widget.dart:28-224](file://lib/project/file_tree_widget.dart#L28-L224)
  - IdeaShell 集成方式：[lib/workbench/idea_shell.dart:45-55](file://lib/workbench/idea_shell.dart#L45-L55)