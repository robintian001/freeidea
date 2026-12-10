# IntelliJ 功能借鉴参考台账

> 目的：我们在仿 IntelliJ IDEA New UI。这份文档记录**从 `intellij-community` 源码实地学到的功能**，
> 每项标注「对方叫什么 / 源码位置 / 我们的接入点 / 依赖 / 成本 / 体感 / 状态」，
> 供后续按 ROADMAP 的「最小步 → 三件套 → 独立提交」节奏逐条落地。
> **本文只调研、不实现**；动手前以 `docs/ROADMAP.md` 为唯一进度真源。
>
> 源码根：`/home/robintian/rustWorkspace/intellij-community`
> 最近更新：2026-12-10

---

## 0. 使用约定
- 状态图例沿用 ROADMAP：`[x]` 已落地 · `[~]` 进行中 · `[ ]` 待办 · `(候选)` 视价值决定。
- 「体感」= 并排打开真 IDEA 时该差异被注意到的程度（⭐ 越多越该先做）。
- 「成本」= 在**我们现有架构**（re_editor + Riverpod + frb/Rust）里实现的相对工作量。
- 每条落地时，把本行状态改 `[~]/[x]`，并在 ROADMAP「当前主攻」区挂一个最小步条目 + commit hash。

## 1. 我们当前已覆盖（对照基线，避免重复造）
真实文件树、多 Tab 编辑器、保存 / 撤销重做、编辑器内 Find/Replace、集成终端（多会话 Tab）、
tree-sitter 语法高亮、Structure 符号面板 + 面包屑可点跳转、Settings 壳（字号 / 主题 Dark-Light）、
New UI 精确色板（`IdePalette` ThemeExtension）、JetBrains 官方文件图标（主题感知）、内嵌 CJK 字体。

---

## 2. A 档 · 编辑器氛围功能（不依赖 LSP，成本最低、最像 IDEA —— 推荐优先）
这些在 IDEA 里大多是 `EditorSettings` / 外观开关，纯渲染层，我们可复用 M4 已有数据。

### A1. 方法分隔线（Method Separators）`[候选]` ⭐⭐⭐⭐ · 成本：低
- **IDEA 出处**：开关 `DaemonCodeAnalyzerSettings.SHOW_METHOD_SEPARATORS`；UI 在
  `platform/lang-impl/src/com/intellij/application/options/editor/EditorAppearanceConfigurable.kt`
  （`myCbShowMethodSeparators`，Settings → Editor → General）。表现为顶层声明之间一条贯穿的细横线。
- **我们的接入点**：`lib/editor/code_editor.dart`。分隔线位置 = 顶层符号的起始行，
  **直接复用 M4 的 `psi_service.symbols()` / `find_symbols`**（已带容器归属 + 0-based 行号），
  在行绘制层对「顶层容器符号所在行」上方画淡线；色值走 `IdePalette` 新增 token（勿硬编码 hex）。
- **依赖**：无新引擎；符号数据已有。
- **体感**：打开较长文件时一眼可见，是「像不像 IDE」最直观的差异之一。

### A2. 缩进参考线（Indent Guides）`[候选]` ⭐⭐⭐⭐ · 成本：低
- **IDEA 出处**：`EditorSettings.isIndentGuidesShown()` / `setIndentGuidesShown()`
  （`platform/editor-ui-api/src/com/intellij/openapi/editor/EditorSettings.java` L95-96）；
  按每行前导空白层级画垂直对齐竖线，光标所在缩进层级会高亮。
- **我们的接入点**：`lib/editor/code_editor.dart` 背景绘制层。算法纯字符串：
  逐行取前导空白宽度 → 在对应列画竖线；当前光标 indent 层级用 accent 提亮。
- **依赖**：无。
- **体感**：深嵌套代码（Rust/Dart）里非常明显。

### A3. 右侧边线 / 硬换列标记（Right Margin）`[候选]` ⭐⭐ · 成本：很低
- **IDEA 出处**：`EditorSettings.isRightMarginShown()`（L74）、`getRightMargin(project)`（L297）。
  默认第 80/120 列一条竖线。
- **我们的接入点**：`lib/editor/code_editor.dart` 背景层画一条定列竖线；列宽 = 字号 × 单字符宽。
- **依赖**：无。

### A4. 括号匹配高亮（Match Brackets）`[候选]` ⭐⭐⭐ · 成本：中
- **IDEA 出处**：编辑器把光标落到 `(){}[]` 上时描边配对标点（bracket pair 高亮，随配色方案）。
- **我们的接入点**：`lib/editor/code_editor.dart`。纯扫描：从光标向两侧找配对外层括号 →
  给两端画描边/底色 span（可与语法高亮 span 合并绘制）。
- **依赖**：无（不必等 LSP）。

### A5. 光标行 / 列增强（Caret Row & Column indicator）`[部分已有]` ⭐⭐ · 成本：低
- **IDEA 出处**：Settings → Editor → General 的 appearance 组（`EditorAppearanceConfigurable.kt`）；
  当前行淡底高亮，可选十字光标列参考线。
- **我们的现状**：当前行高亮已有（M2.5 P2）；可补「列参考线」开关。

---

## 3. B 档 · 标志性快捷交互（中等成本，最能体现「这是 IDE」）

### B1. Search Everywhere（双击 Shift）`[候选]` ⭐⭐⭐⭐⭐ · 成本：中
- **IDEA 出处**：`platform/lang-impl/src/com/intellij/ide/actions/searcheverywhere/`。
  是**一组 contributor** 合并成可切 Tab 的列表，实测到的关键类：
  `FileSearchEverywhereContributor`（Files）、`ClassSearchEverywhereContributor`（Classes/Symbols）、
  `ActionSearchEverywhereContributor`（Actions/Settings）；另有 Tabs / Mixed 混列策略
  （`MixedListFactory`、`ContributorDefinedTabsCustomizationStrategy`）。顶部有 `All / Files / Symbols / Actions` Tab 与文本过滤。
- **我们的分阶段落地路线**：
  1. **最小骨架**：一个居中弹层（`showGeneralDialog`）+ 输入框 + 结果列表 + 键盘上下/回车。
  2. **Files contributor**：复用文件树 / `fs_service` 递归按名模糊匹配（先全量后增量）。
  3. **Symbols contributor**：复用 M4 `find_symbols`，跨已打开 buffer 聚合（后续可接 Rust index）。
  4. **Actions contributor**：把我们已有的命令（菜单项、Toggle）做成注册表供检索并执行。
- **依赖**：符号侧已有基础；跨全项目符号索引是 ROADMAP 的 `index`（可后置）。
- **体感**：IDEA 的灵魂入口，做完辨识度极高。

### B2. Recent Files（Ctrl/Cmd+E）`[候选]` ⭐⭐⭐ · 成本：很低
- **IDEA 出处**：独立模块 `platform/recentFiles/`；动作在 `.../recentFiles/frontend/src/com/intellij/platform/recentFiles/frontend/SwitcherActions.kt`
  （IDEA 内部称 "Switcher"，Recent Files / Recent Locations 由它承载）。
- **我们的接入点**：`lib/editor/editor_tab.dart` 的 NotifierController 已维护 Tab 历史/激活顺序，
  只需额外记一个「最近打开/激活」MRU 列表，弹层复用 B1 的列表组件。回车打开、方向键选择。
- **依赖**：无。

### B3. Welcome / Recent Projects 屏 `(候选)` ⭐⭐⭐ · 成本：中
- **IDEA 出处**：`platform/icons/src/expui/welcome/`（New UI 图标）+ welcome 框架（Project / Open / …）。
- **说明**：确认我们目前是否直接进工作台；若是，可加一个启动欢迎页（Recent Projects 列表 + New/Open）。
  需要本地持久化「最近项目」，与 ROADMAP「无持久化」现状冲突 → 需先决定是否引入轻量配置存储。
- **依赖**：项目级持久化（当前未做）。

### B4. Distraction Free / Zoom Mode `(候选)` ⭐⭐ · 成本：低
- **IDEA 出处**：`platform/platform-impl/src/com/intellij/ide/actions/ToggleDistractionFreeModeAction.java`
  （以及 TogglePresentationMode / ZoomMode）——隐藏 chrome 只留编辑器。
- **我们的接入点**：`lib/workbench/idea_shell.dart` 用 provider 控制面包屑/工具栏/状态栏/Stripe 显隐。

---

## 4. C 档 · 需引擎支撑（属 ROADMAP M5–M8 正常路线，打磨期**不插队**）
- **补全 / 诊断波浪线 / 悬停** → M5 LSP 客户端（`rust-analyzer` 验证）。波浪线渲染在 `code_editor.dart`。
- **Git 状态、分支显示、diff 视图、Commit 面板** → M6 VCS（`vcs` 引 git2；状态栏 + 工具条 Commit 图标接真）。
- **Run/Debug（输出面板、断点/调用栈）** → M7（`run` RunConfiguration + DAP）。
- **插件扩展点** → M8（WASM 或 frb 子模块）。
- **Bookmarks / Scratch Files / Live Templates** → 依赖更强引擎或持久化，归入相应里程碑之后。

---

## 5. 建议的落地顺序（下次开工从这里取第一步）
1. **A1 方法分隔线 + A2 缩进参考线**（复用 M4 符号、纯渲染、体感最强）——各作为独立最小步。
2. **A3 右侧边线** 顺手做（同一绘制层）。
3. **B2 Recent Files**（复用 Tab MRU，成本低）。
4. **B1 Search Everywhere** 骨架 → Files → Symbols → Actions 分 4 个提交推进。
5. A4 括号匹配高亮、A5 列线、B4 沉浸模式按反馈穿插。

> 每条动手前，再回 `intellij-community` 对应源码核一遍交互细节（快捷键、Tab 顺序、空态文案），
> 保持「模仿到位」而非「差不多就行」。

## 6. 待深入调研（记备忘，下次继续摸）
- [ ] `EditorAppearanceConfigurable.kt` 里其余 appearance 开关清单（逐条判断可借鉴性）。
- [ ] New UI 工具窗口（Problems / Git / Bookmarks）的底部条形态与我们的 Stripe toggle 差异。
- [ ] Search Everywhere 的排序/打分（`MixedListFactory` / `AutoCompletionProvider`）与空态交互。
- [ ] 配色方案（color scheme）导出格式，能否直接喂我们的 `IdePalette`。
- [ ] 状态栏小组件（Branch / Encoding / 内存指示）真实排布。
