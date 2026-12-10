# openidea 源码学习借鉴报告

> 对象：`/home/robintian/rustWorkspace/openidea`（OpenIDEA —— "The IDE you know, rebuilt in Rust"）
> 目的：提炼它值得 freeidea 借鉴的架构与工程实践，并映射到我们的里程碑 M1–M8。
> 结论先行：**技术栈不同（它是 Tauri + React，我们是 Flutter + Rust），Rust 引擎侧的思想 90% 可直接迁移，前端 UI 只能借鉴概念、不能照搬代码。**

---

## 0. openidea 是什么

- **定位**：用 Rust 重写 IntelliJ IDEA，主打"你熟悉的 IDEA 交互 + 原生性能"。支持 60+ 语言，macOS/Windows/Linux 三端。
- **栈**：`Rust（40+ crate）` 作后端引擎 + `Tauri 2` 作壳 + `React/TS/Vite` 作 UI，插件用 **WebAssembly 组件模型**（wasmtime + WASI p2 + WIT）。
- **性能叙事**（README benchmark，warm cache，5 次中位数）：打开 ~770 文件 Python 工程，窗口出现 0.9s / 就绪 1.1s / 内存 169MB，对比 IDEA 3.1s / 13.2s / 2011MB。有 `perf/compare` 可复现。
- **工程成熟度**：有 DESIGN.md / PRODUCT.md / AGENTS.md / CONTRIBUTING.md / SECURITY.md、cargo-deny（deny.toml）、Playwright e2e、code-intelligence evals（golden 基准）、criterion 性能预算。

对我们最大的价值：它是一个**已经跑通的同类产品的架构答案**，尤其在"Rust 引擎如何切分、FFI 契约怎么定、语言/索引/插件怎么建模"上能少走弯路。

---

## 1. 架构分层对比

| 维度 | openidea | freeidea（现状） | 差异说明 |
|---|---|---|---|
| 引擎 | Rust，`crates/ide-*` 40+ 个 crate | Rust，`rust/src/*` 单 crate 多 mod | 它用 workspace 多 crate 强制边界，我们单 crate |
| UI | Tauri webview + React | Flutter | 完全不同 |
| FFI | Tauri command + `specta` 生成 TS 绑定 | flutter_rust_bridge 生成 Dart 绑定 | 目标一致，工具不同 |
| 状态 | Zustand + actions/contributions | Riverpod providers | 概念可映射 |
| 插件 | WASM 组件（WIT 接口，sandboxed） | M8 计划（WASM 或 frb 子模块） | 它给了完整答案 |
| 语言 | `languages/<id>.toml` 声明式 | M4 计划 tree-sitter | 可直接抄结构 |
| 索引 | `redb` + `nucleo` 模糊匹配，增量持久化 | open question（sled vs sqlite） | 它已选 redb |

---

## 2. 重点借鉴清单

### A. Rust 引擎：按领域拆 crate，靠 `ide-core` 共享类型

它的 `crates/` 拆分（每个一个领域，互相不碰内部实现，只依赖 `ide-core` 的共享类型）：

```
基础设施:  ide-core（ids/text/event/error/settings/pty/process…）
文本与语法: ide-text  ide-syntax  ide-language  ide-vfs
检索与索引: ide-index  ide-search
协议:      ide-jsonrpc  ide-lsp  ide-dap
版本控制:  ide-vcs  ide-svn  ide-github
运行/调试: ide-run  ide-coverage  ide-profiler
外围能力:  ide-db  ide-http  ide-web  ide-terminal  ide-ssh  ide-remote
工作台:    ide-workspace  ide-command  ide-extension  ide-plugin  ide-host
生态:      ide-flutter  ide-android  ide-jvm-*  ide-notebook  ide-mcp  ide-agent …
```

**借鉴点**：
- 我们现在是单 crate 里 `buffer/psi/index/...` 空 mod 锚点（M1 决策合理，别过早拆）。但**它给出的领域清单可以校准我们的 mod 划分**——比如我们缺 `ide-vfs`（虚拟文件系统，统一本地/远程/git 内容的读取层）、`ide-search`（全局搜索独立于 index）、`ide-command`（命令系统独立 crate）。
- **规则值得抄**："one domain each, depend on ide-core for shared types, never reach into another crate's internals"。等我们某个 mod 稳定后，M4/M5 起可考虑升级为独立 crate（workspace），用编译器强制边界，避免 Rust 侧内部互相 import 成一团。
- **落地下一个动作**：把 `rust/src/core/` 明确成"只放跨领域共享类型（ids/text coordinates/event/error）"，对齐 ide-core 职责。我们现在 core 只有 paths + error，后续把 `BufferId / FilePos / IdeEvent` 等也归到 core。

### B. FFI / IPC 契约（★ 最高优先级，直接指导我们的 M2）

这是对我们最有用的部分，因为 freeidea 的 FFI 边界硬约束正是我们要定的：

1. **文本坐标统一**：它规定"IPC 坐标一律 0-based 行、**UTF-16** 列/offset，集中在 `ide-core::text`"。
   - 我们的 [fs.rs](../rust/src/api/fs.rs) 目前返回的是路径与字节 offset，还没定列/offset 语义。**必须在 M2 写 buffer 之前就定死坐标规则**，否则 Dart ↔ Rust 每次换算都是隐藏 bug。Flutter 的 `TextPosition` 是 UTF-16 code unit，正好和这套对齐——建议直接采用 0-based 行 + UTF-16 列。
2. **双通道事件模型**：
   - 低频状态变化（诊断、任务进度、文件事件）→ **单一事件总线** `IdeEvent`（后端 `EventSink` → 一个 `ide://event` 事件）。
   - 高频字节流（终端输出、搜索命中、进程输出）→ **不走总线**，走"每请求一个 `Channel<T>`"。
   - 这正好印证并细化了我们架构文档里"`#[frb(stream)]` 桥到 Dart Stream"的设想。**建议**：freeidea 也分两类——`ide_event` 用一个 `Stream<ServerEvent>` 广播低频事件；终端/LSP 通知用按需创建的独立 `Stream`。别把所有东西塞一个流。
3. **可取消的长任务**：UI 侧分配 `RequestId`，后端 `cancel_request` + `CancellationToken`。长活永不阻塞 UI/command 线程（`spawn_blocking`/rayon）。
   - 我们 M4/M5 的"索引进度 / LSP 请求"要照此设计，别做同步阻塞 FFI。
4. **每个命令返回 `IdeResult<T>`，在 crate 边界转换内部错误**。我们现在 fs 用 `Result<_, String>` 直接抛字符串。建议 M2 起：Rust 侧统一 `IdeError`（已有雏形）→ 边界转成结构化错误码传给 Dart，而不是裸字符串。

### C. 语言定义 = 声明式 TOML manifest（★ 强烈建议抄）

`languages/dart.toml` 一个文件把一门语言全配齐：

```toml
id = "dart"
name = "Dart"
extensions = ["dart"]
line-comment = "//"
block-comment = ["/*", "*/"]
indent = { tab-size = 2, insert-spaces = true }
tree-sitter = "dart"                    # 语法高亮/PSI 用哪个 grammar

[[language-servers]]                     # LSP server 怎么起
name = "dart"
command = "dart"
args = ["language-server", "--protocol=lsp"]
root-markers = ["pubspec.yaml", "analysis_options.yaml"]   # 工程根探测
initialization-options = { flutterOutline = true }
install-hint = "Install the Dart SDK ..."  # 没装时的用户提示

[debugger]                                # DAP 怎么起
adapter = "dart"
command = "dart"
args = ["debug_adapter"]
```

**借鉴点**：
- 我们用 `mod lang` 硬编码语言注册（架构文档 M4 规划）是**错误方向**。应该学它——**用数据而非代码定义语言**：每门语言一个 `assets/languages/<id>.toml`，Rust 侧写一个通用 loader 解析成 `LanguageDef { detection, comments, indent, tree_sitter_grammar, lsp_servers[], dap }`。
- 好处：加一门语言 = 加一个 TOML，不改引擎代码；且天然支持"插件贡献语言"（见 E）。
- 它一共 99 个 TOML，说明这套 schema 已经被验证足够通用。
- **落地**：M4 起 `lang` mod 的第一行代码就应该是 `LanguageDef` 的 TOML schema + 解析器，而不是 `match lang { "dart" => ... }`。

### D. 索引存储 = `redb` + `nucleo`（★ 直接回答我们的 open question #3）

架构文档 open question #3 问的是"sled（纯 Rust）vs SQLite"。openidea 给了第三种答案：

- **`redb`**（纯 Rust 嵌入式 KV，ACID，无 C 依赖，比 sled 更活跃）。
- 关键策略（`ide-index/src/store.rs` 注释）：
  - "**持久化文件记录，重启只重新解析改过的文件**"——增量索引，按 mtime 判断。
  - "**查询跑在内存快照上，数据库只在启动时读一次，之后增量写**"——读写分离，避免查询打盘。
  - `SCHEMA` 版本号常量，编码变更时 bump（它已经到 5）。
  - redb 页缓存默认会涨到 1GiB，手动限到 64MiB。
- 模糊匹配用 `nucleo`（helix 同款，高性能 fuzzy matcher），不是自己写打分。

**借鉴点 / 决策建议**：
- 我们的索引选型直接改成 **redb**（比 sled 稳，比 sqlite 少一层 C 依赖，纯 Rust 便于交叉编译）。SQLite 只在需要"外部工具可视化检查"时才考虑；对 IDE 内部索引，redb 更轻。
- **照抄它的三条策略**：内存快照查询 + 启动读一次 + 增量写；按 mtime 做脏判定；schema 版本号；缓存上限。**这些是它踩坑后的经验，直接省我们一轮重构。**
- 模糊搜索（Go to Symbol / Search Everywhere）用 `nucleo`，别手写 Levenshtein。

### E. 插件系统 = WASM 组件模型 + WIT + capability gating（★ 回答 open question + M8）

架构文档 M8 写的是"WASM 或 frb 子模块动态加载"，openidea 给出了完整的工业级答案：

- 插件是 **wasm32-wasip2 的 WebAssembly 组件**（wasmtime + component model + WASI preview 2）。
- 接口用 `wit/` 下的 **WIT 文件**定义（它有 35 个：`fs / indexing / completion / diagnostics / hover / rename / vcs / run / database / mcp / views / …`），版本化 `openidea:plugin@1.22.0`。
- **沙箱 + capability 授权**：插件默认无 fs/网络/进程/环境变量权限；文件通过 `fs`、`workspace` 导入接口读；其余能力由 `plugin.toml` 声明并**门控**，"缺的就是 `error::denied`"。
- **数据插件零代码**：只贡献主题/图标/语言/菜单/设置的插件不需要编译，纯数据（`harbor-night` 主题、`material-icons` 图标、`solidity` 语言）。
- **world 分层**：`plugin`（基础）、`plugin-syntax`（贡献语法）、`plugin-providers`（贡献编辑器 provider）——按需 include，避免小插件背大接口。
- **向前兼容承诺**：1.x 只加新接口/可选导出，2.0 用 host 侧 adapter 让 1.0 插件继续跑。`openidea-plugin` CLI 负责脚手架/构建/校验/link。
- 官方插件 16 个当范例（`ai-completion / git-toolbox / csv-editor / graphviz / regex-tester / mybatis …`），每个演示一类能力。
- **document-indexer 接口**（`wit/indexing.wit`）：插件可在 `[[contributes.documentIndexers]]` 声明的文件上，让 host 在后台可取消批次里调用 `index`，产出跨文件符号关联（Go to Declaration / gutter markers 直接从 host 图里答，不再回调插件）。这是"插件贡献语义索引"的优雅解法。

**借鉴点 / 决策建议**：
- M8 直接采用 **WASM 组件模型 + WIT**，放弃"frb 子模块动态加载"（那条路要么牺牲沙箱、要么版本脆弱）。wasmtime 有成熟 Rust 集成。
- **现在（M1）就该在 `rust/src/plugin/` 留一个 WIT 目录约定**，哪怕先不实现——文档里把 `wit/` 列为契约锚点，避免后续接口散落在 Rust trait 里（trait 无法跨 WASM 边界，会返工）。
- 学它的 **capability gating**：插件 `plugin.toml` 声明需要的能力（fs.read / network / process / …），host 缺省拒绝。这是安全底座，也回应了我们的 SECURITY 空白。
- 学它的 **数据 vs 代码分层**：主题/图标/语言这类"贡献数据"的扩展，先用 TOML/JSON 清单实现（不需要 WASM），M8 才上真插件运行时候。这样"换主题""加语言"这些高频需求提前解锁。

### F. 工作台贡献点（contributions）解耦 feature 与 shell

`src/workbench/contributions.ts` 定义扩展点，feature 不调用 workbench，而是**注册**自己：

```ts
registerToolWindow({ id: "project", title: "Project", icon: "folder",
                     anchor: "left", component: ProjectView });
// workbench 只渲染已注册的；自动派生 toolwindow.<id> 这个 action 来 toggle
```

- **feature 之间永不互相 import**，只通过 actions / contributions / services 通信。
- **一切用户可触发的行为都是带稳定 id 的 action**，默认快捷键在 `src/platform/keymaps/`。

**借鉴点**：
- 我们 M1 的 [idea_shell.dart](../lib/workbench/idea_shell.dart) 目前是把 ProjectView / EditorArea / Terminal **硬编码组合**的——原型够用，但扩展性差。
- 我们的 [actions/](../lib/actions/) 骨架（`ActionRegistry` + 抽象 `Action`）方向对，但要把这套 **contribution 思想**落地：
  - 定义 `toolWindowRegistry`（左/右/下三个 anchor），`project_view`、`terminal`、未来 `Structure`/`Commit` 都 `register(...)` 而不是写死在 shell 里。
  - `action_id` 与快捷键表分离（我们目前没有 keymap 概念，M2 起补 `actions/keymap.dart`）。
- **落地**：M2 重构 [tool_window.dart](../lib/workbench/tool_window.dart) 时，把它做成"注册式容器"，对齐这个模式。

### G. 设计系统 = tokens 单一来源（★ 回答 open question #1）

架构文档 open question #1 问 `material_ui` 去留。openidea 的做法值得参考：

- `src/styles/tokens.css` 是颜色/度量的**唯一真源**；DESIGN.md / PRODUCT.md 描述设计系统与目标用户。
- **组件里禁止出现 hex 字面量**，只能用 token（CSS Modules + tokens）。
- 字体：Inter（UI）+ JetBrains Mono（代码，`fontFeature: "liga" 0`）。间距走 4px 网格 `--space-*`。
- 主题：Islands Light 默认 + Islands Dark，颜色 token 分 light/dark 两套。
- 图标：`src/ui/icons.tsx` 内联 SVG，**禁止 emoji**。icon-only 按钮必须有 `aria-label` + tooltip。

**借鉴点 / 决策**：
- **移除 `material_ui`**（open question #1 结论）：它对 M1 之后没价值，还会持续报 deprecated。改成我们自己的**主题 token 层**。
- 我们现在散落着 `Color(0xFF2B2B2B)` / `Color(0xFF3C3F41)` 这种硬编码（[idea_shell.dart](../lib/workbench/idea_shell.dart)、[status_bar.dart](../lib/workbench/status_bar.dart) 等）——正是它明令禁止的。
- **落地**：M2 建 `lib/app/theme.dart`，把颜色/字号/间距抽成语义 token（`ideColors.surface`、`ideSpacing.grid`），组件只引用 token。这样后续做 light/dark 切换、Settings 换主题时只改一处。
- 它的 DESIGN.md 本身就是一份很好的"IDE 视觉规范"模板，可拿来改造成我们的 DESIGN.md。

### H. 测试与性能工程（成熟度最高，值得系统抄）

- **Rust**：`cargo nextest`（比 cargo test 快且隔离）、`cargo clippy --workspace --all-targets -- -D warnings`（警告即失败）、`cargo fmt`。**改了某个 `pub fn` 签名就跑该 crate 全量测试**，不偷懒。
- **前端**：vitest 单测与源码同目录（`Foo.test.tsx`）；Playwright e2e（`e2e/`）；`pnpm smoke`（run/debug 真实 server 冒烟）。
- **code-intelligence evals**（★ 很特别）：`pnpm eval` 在 `fixtures/<language>` 真实工程上跑导航/用查找/gutter，和 `evals/<lang>/golden/` 对比，量化"首次反馈时间/完整结果时间"。`evals/budgets.json` 定性能红线。**这是"给 IDE 智能本身写回归测试"的思路**——我们做 M4/M5 时若无此类基准，很容易悄悄退化。
- **性能预算**：`pnpm perf`（UI 帧率/延迟/泄漏）、`pnpm perf:rust`（criterion vs `perf/budgets.json`）。**超预算 = CI 失败**。
- **依赖/安全**：`cargo-deny`（`deny.toml` 管 license + advisory + 重复依赖）、`knip`（前端死代码检测）、`mise.toml`（toolchain 版本固定）。
- **fixtures/**：每种语言一个样例工程，手动 + 自动化共用。

**借鉴点**：
- M1 我们已有 cargo test + flutter analyze + widget test，方向对但浅。
- **近期可加**（成本低、收益高）：
  - Rust 侧 CI 上 `cargo clippy -D warnings` + `cargo fmt --check`（我们现在没强制）。
  - `cargo-deny` 管 license/advisory（引入 redb/wasmtime 后依赖面会变大，早管早省事）。
- **中期借鉴**：M4/M5 给 code-intelligence 建 golden 回归（哪怕先手工 `fixtures/` 冒烟）；性能上给关键路径（打开工程 / 首帧 / 大文件滚动）设可复现脚本 + 基线。
- **fixtures/ 目录现在就建**，放几个测试工程（含 `.git`/`target` 等被忽略项），让 [fs_test.rs](../rust/src/api/fs_test.rs) 和 widget 测都用真实目录，而不是纯 tempfile。

### I. 贡献流程文档化（AGENTS.md 模式）

- 它把架构规则、IPC 约定、测试矩阵、验证证据要求全写进 `AGENTS.md` / `CONTRIBUTING.md`，甚至要求"每个 PR 带 reviewer 能直接采信、无需重跑的验证证据（表格：按改动类型给证据形式）"。
- **借鉴**：freeidea 目前只有 README。建议把这份"架构 + FFI 契约 + 里程碑规则 + 提交前检查清单"沉淀成 `AGENTS.md` / `CONTRIBUTING.md`。尤其"改了 Rust api 必须重跑 codegen 并把 `lib/src/rust/` diff 一起提交""IPC 坐标统一 UTF-16"这类**硬约定必须写下来**，否则多人/多轮迭代必然漂移。

---

## 3. 不建议照搬的部分（技术栈差异）

1. **React/Zustand/CSS Modules 这套 UI 实现**：我们是 Flutter，widget 树 + Riverpod 已经覆盖了它 platform/workbench/features 的职责，不要试图 1:1 移植目录结构。只搬"贡献点解耦""action 注册""feature 不互相 import"这些**概念**。
2. **Tauri command + specta 生成绑定**：我们已有 flutter_rust_bridge，等价能力（Rust 签名 → Dart 类型）已经具备，别为学而换壳。要学的是它**契约设计**（IdeResult / Channel / RequestId 取消），不是 tauri-specta 工具本身。
3. **Remote dev（`ide-host` 的 `openidea-server`）+ JVM/JDT LS 深度集成**：这些是超后期能力（对应我们没排期的大模块），列在这里只为让你知道"边界在哪、以后往哪长"，M1–M8 内不碰。
4. **60+ 语言的完备度**：它是成熟团队工程量，我们应聚焦少数高频语言（Dart/Rust/Python/TS）做深，用 C 节的声明式 TOML 降低边际成本即可，不追求数量。

---

## 4. 落到 freeidea 的行动清单（按里程碑）

**立刻（M1 收尾，低成本）**
- [ ] open question #1 结论：**移除 `material_ui` 依赖**，M2 建主题 token 层。
- [ ] open question #3 结论：索引存储**定为 `redb` + `nucleo`**。
- [ ] M8 结论：插件**定为 WASM 组件模型 + WIT**（放弃 frb 动态加载）。
- [ ] README 里把"FFI 边界硬约定"提为显式规则（改了 api 必重跑 codegen + 提交生成物）。

**M2（编辑器内核）——受 B/G 节指导最深**
- [ ] **先定死文本坐标规则**（0-based 行 + UTF-16 列，集中在 `core/text`），再写 `buffer`。
- [ ] `IdeError` 在 FFI 边界转结构化错误码，取代裸 `String`。
- [ ] `theme.dart` 抽语义 token，清掉组件里的 `Color(0xFF...)` 硬编码。
- [ ] `tool_window` 改注册式（contribution 模式），补 `actions/keymap.dart`。
- [ ] CI 上 `cargo clippy -D warnings` + `cargo fmt --check` + `cargo-deny`。

**M3（终端）——受 B 节指导**
- [ ] 终端字节流走**独立 per-session Stream**（对齐它的 Channel），不挤事件总线；低频事件走统一 `Stream<ServerEvent>`。
- [ ] 长任务用 `RequestId` + 取消令牌。

**M4（PSI / 语言）——受 C/D/H 节指导**
- [ ] 语言用**声明式 `assets/languages/<id>.toml`** 定义（grammar + LSP + DAP + 注释/缩进 + install-hint），写通用 loader。
- [ ] 索引落 **redb**：内存快照查询 + 启动读一次 + 增量写 + mtime 脏判定 + schema 版本号 + 缓存上限。
- [ ] 建 `fixtures/`，给语言/索引做 golden 冒烟测试。

**M5（LSP）**
- [ ] 沿用语言 TOML 里的 `[[language-servers]]` 段起 server；`root-markers` 探测工程根。

**M8（插件）——受 E 节指导**
- [ ] 起 `wit/` 目录，先定 `fs / indexing / completion / diagnostics` 几个核心接口。
- [ ] 数据型扩展（主题/图标/语言）先用清单文件实现，无需 WASM 运行时。
- [ ] 插件 `plugin.toml` capability 门控，缺省拒绝。

---

## 5. 一句话总结

openidea 帮我们**预答了三个 open question（material_ui 去留、索引选型、插件方案）**，并给出了四类可直接迁移的工程范式：**领域化 Rust crate 边界、UTF-16 坐标 + 双通道事件 + 可取消长任务的 FFI 契约、声明式语言 TOML、redb 增量索引**。前端只能搬"贡献点 / action 注册 / feature 隔离"的概念。**最值得现在就做的，是把它的文本坐标契约（B.1）和索引存储策略（D）定下来——这两条越晚定返工越贵。**
