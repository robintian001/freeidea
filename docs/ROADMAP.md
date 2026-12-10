# freeidea 路线图与进度台账（唯一真源）

> 这是工程的单一 backlog。每天的推进都从这里取"下一个最小步"，做完即更新状态并提交。
> 目的：项目庞大、周期长，用实体台账防止跨会话失忆、重复劳动或走弯路。

## 推进节奏（每个小步都照做）
1. 从本文件挑/确认下一个最小步（一次只做一件、可独立提交）。
2. 写代码（遵守 `lib/app/theme.dart` token 单源、组件内不出现 hex 字面量）。
3. 验证三件套（改到 `rust/src/api/**` 需先重跑 codegen，见下）：
   - `flutter analyze` → No issues
   - `flutter test` → 全绿（当前基线 32 个用例）
   - `flutter build linux --debug` → ✓
4. 结构性改动额外跑运行冒烟：`DISPLAY=:0 ./build/linux/x64/debug/bundle/freeidea`，
   日志 `grep` 零 `EXCEPTION/RenderFlex/Bad state`（`Timed out waiting for OpenGL frame`
   是 WSLg 无合成器警告，非崩溃，可忽略）。
5. 独立提交（信息说清改了哪个模块、验证结论），并回到本文件更新勾选。

## 环境与约束（每次开工前留意）
- 跑 cargo/flutter/git 前：`export NO_PROXY=127.0.0.1,localhost,::1,0.0.0.0` 且 unset 代理；
  git 访问 `~/.ssh` 需提升权限。
- 改 `rust/src/api/**` 后必须重跑 `flutter_rust_bridge_codegen generate`（二进制在
  `~/.cargo/bin`），并把 `lib/src/rust/**` 的 diff 一并提交；生成物禁止手改。
- 主要开发目标 Linux（WSLg）；Web 目标未适配。
- 本地 Flutter SDK 是 material_ui 的 fork，`analysis_options.yaml` 保留了
  `deprecated_member_use` 豁免（非包问题）。

## 状态图例
`[x]` 已完成并合入 · `[~]` 进行中 · `[ ]` 待办 · `(可选)` 视反馈/价值决定是否做

---

## M1 骨架 + 真实文件树 —— ✅ 完成
- [x] main.dart 拆分为 workbench / project / editor
- [x] Riverpod 服务图 + fake service 注入点
- [x] Rust `api/fs.rs` 懒加载目录树 + 忽略规则 + fixtures 测试
- [x] 工程化收尾：移除死依赖、主题 token 化、最小 CI（GitHub Actions）、cargo-deny
- [x] buffer/psi/index/lang/vcs/terminal/run/plugin 空 `mod.rs` 锚点

## M2 编辑器内核 —— ✅ 完成
- [x] `core/text` 文本坐标地基（UTF-16 列 + 行索引换算）
- [x] `buffer` ropey 内核 + BufferId 句柄 FFI（大文本不进参数）
- [x] 编辑器接 Rust buffer：多 Tab、打开文件、编辑最小 diff 单向回写
- [x] 保存链路：`fs.write_text` FFI + Ctrl/Cmd+S 写盘清脏 + 非脏跳过
- [x] 保存入口可见化：File 下拉（Save/Save All/Close）+ 状态栏脏计数 + Ctrl/Cmd+W
- [x] 项目文件树可滚动（修大目录 RenderFlex 溢出）
- [x] Edit 菜单接真实撤销/重做（活动编辑器控制器注册；与 re_editor 内置共享历史）
- [ ] `(可选)` Rust buffer.undo 接 UI —— 已评估：re_editor 内置撤销够用、双向回填高成本低收益，暂缓

## M2.5 New UI 视觉保真 —— ✅ 完成（微调持续，见"当前主攻"）
- [x] P1 主题地基切 IntelliJ IDEA New UI Dark（精确色板 + IdeFonts + 度量 token + useMaterial3）
- [x] P2 编辑器表面：圆角 Tab + 文件图标 + 行号 gutter + 光标/选区/当前行
- [x] P3 工具窗口条（左/右 activity bar）与 New UI 布局重排 + Terminal 面板观感
- [x] P4 顶部/底部 chrome（菜单 hover / 工具栏 / 面包屑 / 状态栏）
- [x] P5 文件树精修（定高行 / 旋转 chevron / 缩进对齐 / 选中色）
- [x] 内嵌 JetBrains Mono（pubspec 注册四字重 + 仓库卫生 gitignore 整包）

---

## 当前主攻：视觉 / 体验打磨（不开新里程碑，先把已有一亩三分地做精细）
> 排序原则：先做"每天用得到、能立刻体感像 IDEA"的；每个都是独立小步。
- [ ] 并排目测微调：New UI 色值/条高/字距（⏳ 用户周末处理，随时插单，改动仅 token）
- [x] Find/Replace 基础版：编辑器内查找高亮 + 逐个/全部替换，Edit 菜单 Find.../Replace... 接真（复用 re_editor CodeFindController，Ctrl+F/H/Esc 内置，New UI 自绘栏）
- [x] Tab 右键菜单：Close / Close Other Tabs / Close Tabs to the Right / Close All Tabs（showMenu 避开主击手势；notifier 新增 closeOthers/closeRight/closeAll）
- [x] 项目视图右键菜单：新建文件/目录、删除、重命名（扩 `api/fs.rs` create_file/create_dir/delete_path/rename_path + 重跑 codegen；删除弹 New UI 确认框、新建/重命名走输入框；改后 invalidate fileTreeProvider 刷新，命中已开 Tab 自动关）
- [x] 状态栏交互壳：编码 / 缩进 / 语言 拆为三个可点片段，弹 New UI 下拉（选中更新标签；真实副作用待 M4/M5）
- [x] Settings 对话框壳：左侧条齿轮弹出 New UI 设置窗；编辑器字号真接（editorFontSizeProvider → code_editor 即时重建 style）；主题 Dark/Light 真接（themeModeProvider → MaterialApp.themeMode）
- [x] light 主题第二套 token：`IdeColors` 常量重构为 `IdePalette extends ThemeExtension`（dark+light），116 处使用点全量迁到 `context.ide`，Settings 主题菜单可即时切换（light 精确色值待 A 轨并排微调）
- [x] 文件类型 SVG 图标集：`flutter_svg` + `assets/icons/filetypes/`（手绘 New UI 近似：dart/rust/markdown/toml/yaml/json/image/file）；`file_icons.dart` 的 `fileTypeIcon()` 按扩展名映射，文件树 + Tab 接入（目录仍走 Material 随主题染色）；日后可直接覆盖同名 SVG 换官方 file-icons 全集
- [ ] 借鉴功能台账（仅调研，不实现）：`docs/intellij-feature-reference.md` —— 从 `intellij-community` 源码实地学到的可抄功能清单，按 A 编辑器氛围 / B 标志性交互 / C 需引擎（M5+）分档，含对方出处·我们接入点·成本·体感；下次开工从这里取第一步（首选 A1 方法分隔线 + A2 缩进参考线）

---

## M3 终端 —— ✅ 完成（多终端 Tab 已接）
- [x] Rust 侧 `terminal` 引 portable-pty，起 PTY 会话（`terminal/mod.rs` 全局注册表 + reader 线程 → mpsc；`$SHELL`/`/bin/sh`，`TERM=xterm-256color`；cargo 集成测起 sh 验回读）
- [x] frb Stream 把 PTY 输出以字节流推给 Dart（`api/terminal.rs` 用 `StreamSink<TerminalChunk>`→Dart `Stream<Uint8List>`；首次引入 async/stream，已重跑 codegen）
- [x] Dart 侧引 xterm.dart 渲染，替换现占位 Terminal 面板（`xterm: ^4.0.0`，3.5.0 与本 SDK 的 KeyEvent API 不兼容；`terminal_service.dart` 可 fake 包装；`terminal_panel.dart` utf8 流式解码喂 `Terminal.write`）
- [x] 多终端 Tab（`terminal_sessions.dart`：`NotifierProvider`（非 autoDispose）持有会话列表+激活 key；`TerminalSession` 封装 xterm `Terminal` 模型+PTY id+输出订阅，生命周期独立于视图→切 Tab/折叠面板 shell 保活、后台输出继续累积；`terminal_panel.dart` `TerminalPanelHost` 头部 Tab 栏+新建「+」+折叠「✕」，只渲染激活会话（ValueKey 绑定，重挂不丢模型）；`LeftStripe` 补 Terminal 图标接 `_showTerminal` toggle 重开；FakeTerminalService 覆盖，idea_shell 测验证折叠/重开复用同一会话不起新 PTY）；cwd 跟随项目根 ✓（`projectRootProvider`）、resize 回传 ✓（`terminal.onResize`→`service.resize`）

## M4 PSI + 语法高亮 —— ✅
- [x] `psi`/`lang`/`index` 引 tree-sitter，按语言解析（`rust/src/psi/mod.rs`：tree-sitter 0.26 + tree-sitter-rust 0.24 + tree-sitter-dart 0.3 + streaming-iterator 0.1；`LanguageId::from_extension` + 每语言 highlights query（节点名经 sexp dump 实测校正）+ `HighlightKind` 10 分类；`highlight(lang, code)` 产出按 start asc / narrow-after 排序的 byte-offset span；6 个 psi 测验证两种语法能 parse + query 能编译 + 四主类 capture + span 有序不越界）
- [x] 高亮上色接入编辑器（非 CustomPainter，改走 re_editor `CodeLineEditingController.spanBuilder`，保留选区/搜索高亮语义；`api/psi.rs` 新增 `highlight_buffer(buffer_id)` / `detect_language(extension)`，边界层把 UTF-8 byte 偏移→UTF-16 code unit 偏移（ASCII 直通 + 非 ASCII char_indices 二分），Dart 侧直接 substring 切行；`psi_service.dart` 薄包装；`code_editor.dart` 缓存 `_spans`/`_lineStartsUtf16` + `buildHighlightSpan` 纯算法（逐 char 分配 kind → 同色合并）；`IdePalette` 新增 10 个 syntax* token，dark 参考 Darcula、light 参考 JetBrains Light；中文 string literal utf16 切片测 + 6 个 buildHighlightSpan 测）
- [x] 符号索引 → Structure 工具窗口、面包屑可点跳转（`crate::psi::symbols(lang, code)` 递归下降 + 节点类型表提取 function/method/struct/enum/trait/field/const/namespace，带容器归属与 0-based 行号，Rust/Dart 双语法，6 个 psi 测；`api/psi.rs` 新增 `find_symbols(buffer_id)` 镜像 `Symbol/SymbolKind`，重跑 codegen 提交生成物，3 个集成测；Dart 侧 `psi_service.symbols()` + `structure_panel.dart`（`buildStructureRows` 纯函数分组/缩进/孤儿兜底 + ToolWindow 列表，点击 `revealEditorLine` 设 re_editor 选区并 `CodeScrollController.makeVisible` 跳行）；编辑器接入自建 `CodeScrollController`；面包屑末段（活动文件）改 `PopupMenuButton` 按需取符号弹出即跳，实现面包屑可点跳转；6 个 Structure 测含分组 + 渲染 + 点击安全 no-op）

## M5 LSP 客户端 —— ⬜
- [ ] 通用 LSP 客户端（stdio/jsonrpc）
- [ ] 补全、诊断（波浪线）、悬停；接入 rust-analyzer 验证

## M6 VCS —— ⬜
- [ ] `vcs` 引 git2；状态探测 + 分支显示接状态栏
- [ ] diff 视图 + commit 面板（工具条 Commit 图标接真）

## M7 Run/Debug —— ⬜
- [ ] `run` RunConfiguration + 运行（输出面板）
- [ ] `DAP` 调试客户端（断点/调用栈，工具条 Debug 接真）

## M8 插件系统 —— ⬜
- [ ] WASM 或 frb 子模块动态加载扩展点

---

## 维护约定
- 本文件只增改状态、不随意删历史；大调整在提交信息里说明。
- 每完成一个 `[ ]`→`[x]` 并附对应 commit（可在行尾标注短 hash）。

## 已知问题（Known Issues）

### KI-1 WSLg 窗口最大化后鼠标点击落点纵向偏移（未解决，延后）
- **现象**：Windows 11 + WSL2 + WSLg 下运行 `flutter run -d linux`，窗口刚打开点击正常；点「最大化」后，文件树、菜单等点击落点整体向下/向右偏（点 A 却命中下方相邻行），越靠下偏移越明显。
- **已排除（非本产品代码）**：文件树布局 rect 像素级规整（行距恒为 `treeRowHeight=24`），命中/绘制无分歧；`GDK_BACKEND=x11` 仍偏；`R` 热重启仍偏；最大化后文字清晰 → 引擎已按新尺寸正确渲染。综合判定为 **WSLg/GTK 在 Windows 非 100% 显示缩放下的鼠标坐标↔逻辑坐标映射 desync**（原生层），与 Dart/Flutter 及 `lib/project/file_tree_widget.dart` 无关。
- **规避**：① 启动带 `GDK_BACKEND=x11 GDK_SCALE=1 GDK_DPI_SCALE=1`；② 把 Windows「缩放与布局」设为 100% 并注销重登；③ 待评估：runner 启动即全屏并禁用 maximize，绕开该触发路径。
- **重开条件**：需要真正支持 WSLg 最大化交互时再处理；届时优先验证 ① 能否固化进 `linux/runner/main.cc` 的 `setenv`。
