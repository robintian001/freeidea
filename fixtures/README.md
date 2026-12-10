# fixtures —— 测试用样例工程

放**最小、可预测、含边界情况**的样例目录，供 Rust 侧 `read_dir_once` 单测与 Dart 侧
`FileTreeWidget` 测试对**真实磁盘布局**做断言，而不是每次都用 `tempfile` 现造。

## 为什么需要

`rust/src/api/fs.rs` 的内联单测目前用 `tempfile::TempDir` 即时构造，覆盖了忽略/排序/边界，
但缺一个"贴近真实工程、含被忽略目录"的稳定样本。fixture 提供：

- 稳定的目录结构，断言可读、可复现；
- 天然的忽略规则验证对象（`.git` / `target` / `.dart_tool` 必须被 `read_dir_once` 过滤掉）；
- 未来 M4 索引、M6 VCS、`language_smoke` 类测试的共用输入（借鉴 openidea 的 `fixtures/`）。

## 目录说明

### `hello-dart/`
一个模拟 Dart/Flutter 工程，用于验证文件树与忽略规则：

| 路径 | 期望被 `read_dir_once` 处理 |
|---|---|
| `pubspec.yaml` | 显示（文件） |
| `lib/main.dart`、`lib/greeter.dart` | 展开 `lib` 后显示 |
| `bin/run.dart` | 展开 `bin` 后显示 |
| `test/greeter_test.dart` | 展开 `test` 后显示 |
| `target/` | **过滤**（在 `core::paths::IGNORED` 中，且随本仓库提交） |

> **关于 `.git` / `.dart_tool`**：这两个目录虽在 `IGNORED` 列表里，但 git 本身无法跟踪
> 嵌套 `.git` 目录、且根 `.gitignore` 忽略了 `.dart_tool/`，所以它们不会随 fixture 提交、
> clone 后不存在。对这两个名字的过滤，由 `fs.rs` 里基于 `tempfile::TempDir` 的
> `read_dir_once_filters_ignored_names` 单测在**运行时现造目录**来覆盖；本 fixture 里
> `target/` 是唯一能随仓库持久保存的被忽略样本，`read_dir_once_filters_ignored_in_real_fixture`
> 用它做真实布局断言。

### `mixed-rust/`
一个模拟 Rust 工程（`Cargo.toml` + `src/main.rs`），用于验证跨语言根目录识别
（`.git`/`target` 同样应被忽略）。

## 使用方式（示例）

Rust 侧（供未来集成测试引用；当前内联单测仍自给自足）：
```rust
let nodes = read_dir_once("fixtures/hello-dart".into()).unwrap();
// 断言：lib/bin/test 在场，.git/target/.dart_tool 不在场
assert!(nodes.iter().any(|n| n.name == "lib"));
assert!(!nodes.iter().any(|n| n.name == ".git"));
```

Dart 侧 widget 测试可继续用假 `FsService`（见 `test/workbench/idea_shell_test.dart`）；
当需要接真 IO 的集成测试时，指向本目录做端到端断言。

## 约定

- 只放**测试输入**，不放被测代码。
- 保持体积 tiny（几 KB），别塞大文件。
- 每个 fixture 顶部或本 README 里写清"它验证什么"。
- 需要被 git 跟踪的空目录，放一个 `.keep` 占位。
