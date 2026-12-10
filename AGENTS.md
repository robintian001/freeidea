# freeidea — 贡献指南（contributor guide）

用 **Flutter + Rust** 仿 IntelliJ IDEA 的桌面代码编辑器 / 完整 IDE。
- **Rust = IDE 引擎**：文件系统、文本缓冲、PSI、索引、LSP、VCS、PTY、运行/调试、插件。
- **Dart = 工作台 + 视图层**：Flutter 组件、布局、动画、事件路由。
- **FFI**：`flutter_rust_bridge 2`（`Stream` + opaque handle）。
- 当前进度：**M1 骨架落地已完成**（布局解耦 + 文件树真实化）。里程碑路线见 [README.md](README.md)，同类项目借鉴分析见 [docs/openidea-study.md](docs/openidea-study.md)。

---

## 目录结构

- `rust/src/api/` — **唯一暴露给 FFI 的模块**（`rust_input: crate::api`）。新增对外接口只加在这里。
- `rust/src/core/` — 跨领域共享基础设施（`paths` 忽略规则、`error` 统一错误、后续 `ids/text/event` 坐标类型）。**不进 FFI**。
- `rust/src/{buffer,psi,index,lang,vcs,terminal,run,plugin}/` — 各领域子系统的架构锚点，按里程碑逐个填充。
- `rust/src/frb_generated.rs`、`lib/src/rust/**` — frb codegen 产物，**不要手改**。
- `lib/app/` — 装配层：`bootstrap`（初始化顺序）、`freeidea_app`（MaterialApp + 主题）、`diagnostics`。
- `lib/workbench/` — 工作台外壳：`idea_shell` + `menu_bar`(类名 `TopMenuBar`) + `toolbar` + `breadcrumb` + `status_bar` + `tool_window` + `split_layout`。
- `lib/project/` — 文件树（M1 主体）：`project_view` + `file_tree_widget` + `file_node`。
- `lib/editor/` — 编辑器区域（M1 占位，M2 全面接入）。
- `lib/services/` — Riverpod provider（Rust 引擎的 Dart 侧门面）：`fs_service`、`project_service`。
- `lib/actions/` — IDE 命令系统骨架（`Action` / `ActionRegistry`）。
- `test/` — Dart 单元 / Widget 测试。`integration_test/` — 端到端冒烟。
- `linux/runner/my_application.cc` — 含 WSLg 环境补丁（关 Impeller / 立即 show / CSD HeaderBar），**不属于产品代码**，见 README。

---

## 硬约定（违反必返工，改动前务必读）

### 1. FFI 边界

- **Dart 永不直接读文件**；所有 IO 走 `lib/services/fs_service.dart` 转发到 Rust。
- **大文本永不进 FFI 参数**：编辑一律走 `BufferId` + `get_range(start, end)`；一次 FFI 调用不传超过 ~100KB 的 `Vec<u8>`/`String`。
- **改了 `rust/src/api/**` 必须重跑 codegen 并把生成物一起提交**：
  ```sh
  flutter_rust_bridge_codegen generate
  ```
  提交前确认 `lib/src/rust/**` 与 `rust/src/frb_generated.rs` 的 diff 一并入组。CI 会校验生成物与手写 API 一致。
- **同步 IO 用 `#[frb(sync)]`**（如 `read_dir_once`）；**长流用 Stream**：终端输出、LSP 通知、索引进度走按需创建的独立 `#[frb(stream)]`，低频状态变化走统一 `Stream<ServerEvent>` 事件总线，不要把所有东西塞进一个流。
- **可取消的长任务**：UI 侧分配 `RequestId`，后端配合取消令牌；长活永不阻塞 UI / FFI 线程（用 `tokio::spawn_blocking` / rayon）。

### 2. 文本坐标（M2 前定死，勿随意改）

- 行 **0-based**，列/offset 统一 **UTF-16 code unit**（对齐 Flutter `TextPosition`）。
- 坐标换算集中在 `rust/src/core/`，Dart 侧不各自实现 offset↔(line,col)。
- M2 写 `buffer` 之前不允许出现第二种坐标语义。

### 3. 错误处理

- Rust 侧统一 `core::error::IdeError`（thiserror）。**在 `api/` 边界把 `IdeError` 转成结构化错误**传给 Dart，而非裸字符串（当前 fs 的 `Result<_, String>` 是 M1 过渡态，M2 起收敛）。
- Dart 侧 `FsException` 等把 FFI 异常包成类型化异常，UI 统一捕获。

### 4. 状态与 UI

- UI 通过 Riverpod provider 拿状态，不在 widget 里直接调 frb 函数。
- 服务 provider 保持可 override（`fsServiceProvider.overrideWithValue(fake)`），Widget 测试必须能脱离 Rust FFI 运行。
- 命名冲突注意：Material 已有 `MenuBar` 类，我们的菜单栏类名必须是 `TopMenuBar`。

### 5. 已定架构决策（见 docs/openidea-study.md）

- **主题**：移除 `material_ui` 依赖；颜色/字号/间距走 `lib/app/theme.dart` 语义 token，**组件里禁止硬编码 `Color(0xFF...)` 字面量**（M2 落地）。
- **索引存储**：`redb`（纯 Rust，内存快照查询 + 启动读一次 + 增量写 + mtime 脏判定 + schema 版本号 + 缓存上限）；模糊搜索用 `nucleo`。
- **插件系统（M8）**：WASM 组件模型 + WIT 接口 + capability 门控（`plugin.toml` 声明权限，缺省拒绝）；数据型扩展（主题/图标/语言）先用清单文件，无需运行时。
- **语言定义（M4）**：声明式 `assets/languages/<id>.toml`（detection + comments + indent + tree-sitter + LSP + DAP + install-hint），用通用 loader，不在代码里 `match` 硬编码。

---

## 常用命令

前置（WSL / 有系统代理的环境）：**先关代理再连本地 VM Service**，否则 WebSocket 被劫持返回 504：
```sh
export NO_PROXY=127.0.0.1,localhost,::1,0.0.0.0
export no_proxy=$NO_PROXY
```

```sh
# 依赖
flutter pub get

# 改了 rust/src/api/** 后重新生成绑定
flutter_rust_bridge_codegen generate

# Rust 单测（内联 #[cfg(test)]，含 fs / paths 边界用例）
cd rust && cargo test --all-targets && cd ..

# Dart / Widget 测试
flutter test

# 静态分析（目标：No issues found!）
flutter analyze

# Linux 桌面产物
flutter build linux --debug
```

未来接入 CI 时应对齐：`cargo fmt --all --check`、`cargo clippy --workspace --all-targets -- -D warnings`、`cargo test --all-targets`、`flutter analyze`、`flutter test`；建议加 `cargo-deny` 管 license/advisory。

---

## 提交前检查清单

- 改了 `rust/src/api/**`：已跑 `flutter_rust_bridge_codegen generate`，生成物 diff 已提交。
- 改了领域逻辑：`cargo test` 全绿；新增行为补内联单测（tempfile / fixtures 造目录）。
- 改了 UI：`flutter test` 全绿；Widget 测用假 provider 覆盖，不触真 FFI。
- `flutter analyze` 无 error。
- 未引入 `Color(0xFF...)` 硬编码、未在 Dart 直接读文件、未把大文本塞进 FFI 参数。
- README / 本文件中的相关约定如受影响已同步更新。
