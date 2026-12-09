# IdeaShell 主壳组件

<cite>
**本文档引用的文件**
- [lib/workbench/idea_shell.dart](file://lib/workbench/idea_shell.dart)
- [lib/workbench/split_layout.dart](file://lib/workbench/split_layout.dart)
- [lib/workbench/menu_bar.dart](file://lib/workbench/menu_bar.dart)
- [lib/workbench/toolbar.dart](file://lib/workbench/toolbar.dart)
- [lib/workbench/breadcrumb.dart](file://lib/workbench/breadcrumb.dart)
- [lib/workbench/status_bar.dart](file://lib/workbench/status_bar.dart)
- [lib/project/project_view.dart](file://lib/project/project_view.dart)
- [lib/editor/editor_area.dart](file://lib/editor/editor_area.dart)
- [test/workbench/idea_shell_test.dart](file://test/workbench/idea_shell_test.dart)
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
IdeaShell 是 FreeIDE 工作台的“主壳”容器，负责将菜单栏、工具栏、面包屑、主内容区（左侧工程树 + 中央编辑器）、终端面板与状态栏组合为统一的 IDE 界面。它采用垂直布局组织各区域，并通过可调整分割面板管理左右分栏；同时提供 Project 侧栏的折叠/展开交互。该文档从架构设计、组件层次、数据流、生命周期、主题与响应式实践等维度进行系统化说明，帮助读者快速理解并扩展 IdeaShell。

## 项目结构
IdeaShell 位于 workbench 层，围绕垂直 Column 布局装配多个子组件：
- 顶部：TopMenuBar（菜单）+ Toolbar（运行/调试等快捷按钮）+ Breadcrumb（路径导航）
- 中部：ResizableSplitRow（左：ProjectView，右：EditorArea）
- 底部：Terminal 面板（可折叠）+ StatusBar（Git 分支、编码、语言信息）

```mermaid
graph TB
A["IdeaShell<br/>垂直布局容器"] --> B["TopMenuBar<br/>菜单栏"]
A --> C["Toolbar<br/>工具栏"]
A --> D["Breadcrumb<br/>面包屑"]
A --> E["ResizableSplitRow<br/>左右分栏"]
E --> E_L["ProjectView<br/>工程视图"]
E --> E_R["EditorArea<br/>编辑器区域"]
A --> F["TerminalPanel<br/>终端面板(可折叠)"]
A --> G["StatusBar<br/>状态栏"]
```

图示来源
- [lib/workbench/idea_shell.dart:29-43](file://lib/workbench/idea_shell.dart#L29-L43)
- [lib/workbench/split_layout.dart:47-70](file://lib/workbench/split_layout.dart#L47-L70)
- [lib/workbench/menu_bar.dart:31-56](file://lib/workbench/menu_bar.dart#L31-L56)
- [lib/workbench/toolbar.dart:10-26](file://lib/workbench/toolbar.dart#L10-L26)
- [lib/workbench/breadcrumb.dart:15-46](file://lib/workbench/breadcrumb.dart#L15-L46)
- [lib/workbench/status_bar.dart:14-35](file://lib/workbench/status_bar.dart#L14-L35)
- [lib/project/project_view.dart:17-43](file://lib/project/project_view.dart#L17-L43)
- [lib/editor/editor_area.dart:18-38](file://lib/editor/editor_area.dart#L18-L38)

章节来源
- [lib/workbench/idea_shell.dart:1-158](file://lib/workbench/idea_shell.dart#L1-L158)
- [lib/workbench/split_layout.dart:1-72](file://lib/workbench/split_layout.dart#L1-L72)

## 核心组件
- IdeaShell：工作台主容器，维护 Project 侧栏与终端面板的显示状态，组装所有 UI 区块。
- ResizableSplitRow：水平可拖拽分割面板，控制左侧宽度并在最小/最大范围内约束。
- _ProjectToggle：Project 侧栏折叠时的窄条切换按钮，点击恢复显示。
- TopMenuBar / Toolbar / Breadcrumb / StatusBar：顶部与底部辅助 UI 组件。
- ProjectView / EditorArea：主内容区的左右两侧，分别承载工程树与编辑器占位。

章节来源
- [lib/workbench/idea_shell.dart:17-55](file://lib/workbench/idea_shell.dart#L17-L55)
- [lib/workbench/split_layout.dart:7-27](file://lib/workbench/split_layout.dart#L7-L27)
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)
- [lib/workbench/menu_bar.dart:9-57](file://lib/workbench/menu_bar.dart#L9-L57)
- [lib/workbench/toolbar.dart:6-26](file://lib/workbench/toolbar.dart#L6-L26)
- [lib/workbench/breadcrumb.dart:11-46](file://lib/workbench/breadcrumb.dart#L11-L46)
- [lib/workbench/status_bar.dart:10-35](file://lib/workbench/status_bar.dart#L10-L35)
- [lib/project/project_view.dart:13-43](file://lib/project/project_view.dart#L13-L43)
- [lib/editor/editor_area.dart:14-38](file://lib/editor/editor_area.dart#L14-L38)

## 架构总览
IdeaShell 作为顶层 StatefulWidget，内部通过 State 管理两个纯 UI 状态：是否显示 Project 侧栏、是否显示终端面板。主内容区由 ResizableSplitRow 管理左右分栏，左侧包裹 _ProjectToggle 以支持折叠/展开。终端面板高度固定且可关闭。整体布局遵循“上-中-下”三段式，便于后续接入 ToolWindow 全局布局与 Provider 状态管理。

```mermaid
classDiagram
class IdeaShell {
+build(context) Widget
-_showProjectView : bool
-_showTerminal : bool
-_buildMainArea() Widget
-_buildTerminalPanel() Widget
}
class _ProjectToggle {
+visible : bool
+onToggle : VoidCallback
+child : Widget
+build(context) Widget
}
class ResizableSplitRow {
+left : Widget
+right : Widget
+initialLeftWidth : double
+minLeftWidth : double
+maxLeftWidth : double
+dividerWidth : double
+build(context) Widget
}
class ProjectView
class EditorArea
class TopMenuBar
class Toolbar
class Breadcrumb
class StatusBar
IdeaShell --> _ProjectToggle : "包裹左侧"
IdeaShell --> ResizableSplitRow : "左右分栏"
ResizableSplitRow --> ProjectView : "左侧"
ResizableSplitRow --> EditorArea : "右侧"
IdeaShell --> TopMenuBar : "顶部"
IdeaShell --> Toolbar : "顶部"
IdeaShell --> Breadcrumb : "顶部"
IdeaShell --> StatusBar : "底部"
```

图示来源
- [lib/workbench/idea_shell.dart:17-55](file://lib/workbench/idea_shell.dart#L17-L55)
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)
- [lib/workbench/split_layout.dart:7-27](file://lib/workbench/split_layout.dart#L7-L27)
- [lib/project/project_view.dart:13-43](file://lib/project/project_view.dart#L13-L43)
- [lib/editor/editor_area.dart:14-38](file://lib/editor/editor_area.dart#L14-L38)
- [lib/workbench/menu_bar.dart:9-57](file://lib/workbench/menu_bar.dart#L9-L57)
- [lib/workbench/toolbar.dart:6-26](file://lib/workbench/toolbar.dart#L6-L26)
- [lib/workbench/breadcrumb.dart:11-46](file://lib/workbench/breadcrumb.dart#L11-L46)
- [lib/workbench/status_bar.dart:10-35](file://lib/workbench/status_bar.dart#L10-L35)

## 详细组件分析

### IdeaShell 主壳
- 职责：装配垂直布局的所有区域，维护 Project 侧栏与终端面板的可见性。
- 布局策略：使用 Scaffold + Column，顶部三行（菜单/工具栏/面包屑），中部 Expanded 承载主内容区，底部条件渲染终端面板与状态栏。
- 状态管理：_showProjectView 与 _showTerminal 为纯 UI 状态，未来可迁移至 Provider 以配合 ToolWindow 全局布局。

```mermaid
flowchart TD
Start(["进入 IdeaShell"]) --> Build["构建 Column 布局"]
Build --> Top["顶部: 菜单/工具栏/面包屑"]
Build --> Main["中部: _buildMainArea()"]
Build --> Term{"_showTerminal ?"}
Term --> |是| Terminal["_buildTerminalPanel()"]
Term --> |否| SkipTerm["跳过终端面板"]
Build --> Bottom["底部: StatusBar"]
Main --> Split["ResizableSplitRow(left=ProjectView, right=EditorArea)"]
Split --> Toggle["_ProjectToggle(visible=_showProjectView)"]
Terminal --> Close["点击关闭 -> setState(_showTerminal=false)"]
Toggle --> Show["点击 -> setState(_showProjectView=true)"]
```

图示来源
- [lib/workbench/idea_shell.dart:29-55](file://lib/workbench/idea_shell.dart#L29-L55)
- [lib/workbench/idea_shell.dart:57-118](file://lib/workbench/idea_shell.dart#L57-L118)
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)

章节来源
- [lib/workbench/idea_shell.dart:17-118](file://lib/workbench/idea_shell.dart#L17-L118)

### _ProjectToggle 折叠面板
- 作用：当 Project 侧栏被折叠时，提供一个窄竖条按钮用于恢复显示。
- 交互逻辑：
  - visible=true：直接渲染 child（ProjectView）。
  - visible=false：渲染窄条 InkWell，点击触发 onToggle，父级 setState 切换 _showProjectView。
- 视觉细节：旋转文本“PROJECT”，窄条背景色与字体样式统一暗色主题。

```mermaid
flowchart TD
PStart(["_ProjectToggle.build"]) --> Check{"visible ?"}
Check --> |是| RenderChild["渲染 child(ProjectView)"]
Check --> |否| RenderToggle["渲染窄条按钮(InkWell)"]
RenderToggle --> Click["用户点击"]
Click --> Toggle["调用 onToggle -> setState(_showProjectView=true)"]
Toggle --> Rebuild["重新构建 -> visible=true -> 渲染 child"]
```

图示来源
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)

章节来源
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)

### ResizableSplitRow 可调整分割面板
- 职责：实现水平方向的可拖拽分割，左侧固定宽度、右侧自适应填充。
- 关键参数：
  - initialLeftWidth：初始左侧宽度
  - minLeftWidth / maxLeftWidth：左侧宽度的最小/最大值约束
  - dividerWidth：分隔条宽度
- 交互逻辑：
  - MouseRegion + GestureDetector 监听水平拖动
  - onHorizontalDragUpdate 更新 _leftWidth，并使用 clamp 限制在[min,max]区间
  - 拖动期间分隔条高亮，结束拖动后恢复
- 布局结构：Row 包含 left(SizedBox(width=_leftWidth))、分隔条、right(Expanded)。

```mermaid
flowchart TD
SStart(["初始化 _leftWidth = initialLeftWidth"]) --> Build["构建 Row(left | divider | right)"]
Build --> DragStart["onHorizontalDragStart -> _dragging=true"]
DragStart --> DragUpdate["onHorizontalDragUpdate -> _leftWidth += delta.dx"]
DragUpdate --> Clamp["clamp(minLeftWidth, maxLeftWidth)"]
Clamp --> Rebuild["setState -> 重建布局"]
Rebuild --> DragEnd["onHorizontalDragEnd -> _dragging=false"]
DragEnd --> Build
```

图示来源
- [lib/workbench/split_layout.dart:29-70](file://lib/workbench/split_layout.dart#L29-L70)

章节来源
- [lib/workbench/split_layout.dart:1-72](file://lib/workbench/split_layout.dart#L1-L72)

### 顶部与底部辅助组件
- TopMenuBar：静态菜单项列表，M2 计划接入 PopupMenuButton 与 ActionRegistry。
- Toolbar：Run/Debug/Rerun/Commit 图标按钮，M6/M7 接入 Vcs/RunConfig。
- Breadcrumb：根据 projectRootProvider 与 selectedFileProvider 计算路径片段，未选中文件仅显示根。
- StatusBar：左侧 Git 分支（M1 硬编码），右侧编码/缩进/语言推断（基于扩展名）。

章节来源
- [lib/workbench/menu_bar.dart:9-57](file://lib/workbench/menu_bar.dart#L9-L57)
- [lib/workbench/toolbar.dart:6-26](file://lib/workbench/toolbar.dart#L6-L26)
- [lib/workbench/breadcrumb.dart:11-46](file://lib/workbench/breadcrumb.dart#L11-L46)
- [lib/workbench/status_bar.dart:10-35](file://lib/workbench/status_bar.dart#L10-L35)

### 主内容区：ProjectView 与 EditorArea
- ProjectView：封装 ToolWindow，展示工程根名称与 FileTreeWidget。
- EditorArea：上方 TabBar 显示当前文件名，下方根据 selectedFileProvider 决定空提示或 CodeEditorWidget（M1 仅占位，M2 接入 BufferHandle）。

章节来源
- [lib/project/project_view.dart:13-43](file://lib/project/project_view.dart#L13-L43)
- [lib/editor/editor_area.dart:14-38](file://lib/editor/editor_area.dart#L14-L38)

## 依赖关系分析
- IdeaShell 依赖：
  - menu_bar.dart、toolbar.dart、breadcrumb.dart、status_bar.dart
  - split_layout.dart（ResizableSplitRow）
  - editor/editor_area.dart、project/project_view.dart
- ResizableSplitRow 不依赖业务服务，仅依赖 Flutter Material 与系统鼠标光标。
- Breadcrumb 与 StatusBar 消费 Riverpod provider（projectRootProvider、selectedFileProvider）。
- 测试覆盖：idea_shell_test.dart 验证骨架装配与静态文案，避免依赖 Rust FFI。

```mermaid
graph LR
Shell["IdeaShell"] --> Menu["TopMenuBar"]
Shell --> Tool["Toolbar"]
Shell --> Bread["Breadcrumb"]
Shell --> Split["ResizableSplitRow"]
Shell --> Status["StatusBar"]
Split --> Proj["ProjectView"]
Split --> Edit["EditorArea"]
Bread --> Prov["Riverpod Providers"]
Status --> Prov
```

图示来源
- [lib/workbench/idea_shell.dart:11-15](file://lib/workbench/idea_shell.dart#L11-L15)
- [lib/workbench/breadcrumb.dart:1-10](file://lib/workbench/breadcrumb.dart#L1-L10)
- [lib/workbench/status_bar.dart:1-9](file://lib/workbench/status_bar.dart#L1-L9)
- [lib/workbench/split_layout.dart:1-7](file://lib/workbench/split_layout.dart#L1-L7)

章节来源
- [lib/workbench/idea_shell.dart:1-15](file://lib/workbench/idea_shell.dart#L1-L15)
- [test/workbench/idea_shell_test.dart:1-33](file://test/workbench/idea_shell_test.dart#L1-L33)

## 性能考量
- 布局性能：
  - 使用 Expanded 与 SizedBox 精确控制高度/宽度，避免不必要的重建。
  - ResizableSplitRow 仅在拖动时 setState，减少频繁重绘。
- 状态管理：
  - 当前 _showProjectView/_showTerminal 为局部 State，适合纯 UI 状态；未来迁移至 Provider 可降低耦合度。
- 渲染优化：
  - 终端面板与面包屑/状态栏均为轻量静态 UI，建议保持 const 构造以减少重建。
- 输入处理：
  - 分隔条拖动使用 HitTestBehavior.translucent 提升命中区域体验，避免误触。

[本节为通用指导，无需列出具体文件来源]

## 故障排查指南
- 终端面板无法关闭：
  - 检查 _buildTerminalPanel 中的关闭按钮是否绑定 setState(() => _showTerminal = false)。
  - 确认终端面板是否在 Column 中条件渲染。
- Project 侧栏无法展开：
  - 检查 _ProjectToggle 的 onToggle 是否正确调用父级 setState 切换 _showProjectView。
  - 确认 visible 状态与 ResizableSplitRow 的 left 子树一致。
- 分隔条拖动无效：
  - 检查 MouseRegion 与 GestureDetector 的 onHorizontalDrag* 回调是否注册。
  - 确认 _leftWidth 更新使用了 clamp 限制在[min,max]区间。
- 面包屑/状态栏无数据：
  - 确保 Riverpod provider（projectRootProvider、selectedFileProvider）已正确注入。
  - 检查 ConsumerWidget 的 ref.watch 是否被调用。

章节来源
- [lib/workbench/idea_shell.dart:57-118](file://lib/workbench/idea_shell.dart#L57-L118)
- [lib/workbench/idea_shell.dart:121-157](file://lib/workbench/idea_shell.dart#L121-L157)
- [lib/workbench/split_layout.dart:39-70](file://lib/workbench/split_layout.dart#L39-L70)
- [lib/workbench/breadcrumb.dart:15-46](file://lib/workbench/breadcrumb.dart#L15-L46)
- [lib/workbench/status_bar.dart:14-35](file://lib/workbench/status_bar.dart#L14-L35)

## 结论
IdeaShell 以清晰的垂直布局与可调整分割面板为核心，实现了 IDE 主壳的基础能力：菜单/工具栏/面包屑/主内容区/终端/状态栏的完整装配，以及 Project 侧栏的折叠交互。当前阶段聚焦 M1 骨架搭建，后续版本将逐步接入 ActionRegistry、Vcs、RunConfig、BufferHandle 与 ToolWindow 全局布局。通过合理的状态管理与轻量 UI 组件，IdeaShell 具备良好的可扩展性与可维护性。

[本节为总结性内容，无需列出具体文件来源]

## 附录

### 自定义主题适配最佳实践
- 颜色常量集中管理：将背景色（如 #2B2B2B、#3C3F41、#313335）抽取为 Theme 变量，避免散落在各处。
- 文本样式统一：为不同层级（标题、正文、提示）定义 TextStyle 常量，保证一致性。
- 深色模式：利用 ThemeData 的 brightness 与 colorScheme，结合 MediaQuery.platformBrightness 切换主题。
- 字体与字号：为终端、面包屑、状态栏等设置一致的字体族与字号，提升可读性。

[本节为通用指导，无需列出具体文件来源]

### 响应式布局最佳实践
- 使用 LayoutBuilder 或 MediaQuery 获取可用尺寸，动态调整分隔条最小/最大宽度。
- 在小屏设备上考虑隐藏次要区域（如终端面板默认收起），提供显式开关。
- 使用 Flexible/Expanded 替代固定高度，使主内容区自适应屏幕变化。
- 对拖拽分隔条增加阻尼与惯性，提升移动端体验。

[本节为通用指导，无需列出具体文件来源]