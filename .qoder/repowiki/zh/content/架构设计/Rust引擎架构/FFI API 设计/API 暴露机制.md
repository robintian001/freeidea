# API 暴露机制

<cite>
**本文引用的文件**   
- [lib.rs](file://rust/src/lib.rs)
- [api/mod.rs](file://rust/src/api/mod.rs)
- [api/fs.rs](file://rust/src/api/fs.rs)
- [api/simple.rs](file://rust/src/api/simple.rs)
- [core/mod.rs](file://rust/src/core/mod.rs)
- [core/error.rs](file://rust/src/core/error.rs)
- [core/paths.rs](file://rust/src/core/paths.rs)
- [Cargo.toml](file://rust/Cargo.toml)
- [frb_generated.rs](file://rust/src/frb_generated.rs)
- [frb_generated.dart](file://lib/src/rust/frb_generated.dart)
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
10. [附录：新增 API 步骤与最佳实践](#附录新增-api-步骤与最佳实践)

## 简介
本文聚焦 Rust 侧如何通过 `pub mod` 将模块暴露给 FFI 层，并说明基于 flutter_rust_bridge 的初始化流程、API 注册机制、版本管理与向后兼容性策略。同时给出模块组织原则、命名约定、同步/异步 API 的差异与性能影响，以及新增 API 的标准步骤和最佳实践。

## 项目结构
Rust 库以 `rust_lib_freeidea` 为 crate 名，通过 `cdylib` 与 `staticlib` 两种 crate type 输出，供 Flutter 侧通过 flutter_rust_bridge 调用。顶层入口 `lib.rs` 使用 `pub mod api;` 暴露对外 API 模块，内部能力模块则使用 `pub(crate)` 限制在 crate 内可见。

```mermaid
graph TB
A["lib.rs<br/>crate 根"] --> B["api/mod.rs<br/>对外 API 聚合"]
B --> C["api/fs.rs<br/>文件系统 API"]
B --> D["api/simple.rs<br/>示例与初始化"]
A --> E["core/mod.rs<br/>内部核心"]
E --> F["core/error.rs<br/>错误类型"]
E --> G["core/paths.rs<br/>忽略规则"]
H["Cargo.toml<br/>crate 配置"] --> A
I["frb_generated.rs<br/>FFI 桩代码"] --> C
I --> D
```

**图表来源** 
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [core/mod.rs:1-3](file://rust/src/core/mod.rs#L1-L3)
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [frb_generated.rs:81-148](file://rust/src/frb_generated.rs#L81-L148)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)

## 核心组件
- 对外 API 聚合层：`api/mod.rs` 通过 `pub mod fs;` 与 `pub mod simple;` 暴露两个子模块。
- 文件系统 API：`api/fs.rs` 提供目录懒加载、路径存在性检查、文本头部读取等能力，并通过 `#[frb(sync)]` 标记同步暴露。
- 示例与初始化：`api/simple.rs` 包含一个同步示例函数和一个 `#[frb(init)]` 初始化函数，用于演示 flutter_rust_bridge 的初始化流程。
- 内部核心：`core/mod.rs` 聚合 `error` 与 `paths`，其中 `paths` 提供默认忽略规则，`error` 提供统一错误类型及到 `String` 的转换，便于 FFI 边界返回字符串错误。

**章节来源**
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [core/mod.rs:1-3](file://rust/src/core/mod.rs#L1-L3)
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

## 架构总览
Rust 侧通过 flutter_rust_bridge 生成 FFI 桩代码（`frb_generated.rs`），Dart 侧对应生成 `frb_generated.dart`。Rust 函数通过 `#[frb(sync)]` 或 `#[frb(async)]` 暴露，`#[frb(init)]` 用于应用级初始化。Dart 侧通过 `RustLib::init` 完成桥接初始化，随后即可调用生成的 API。

```mermaid
sequenceDiagram
participant Dart as "Dart 应用"
participant FRBDart as "frb_generated.dart<br/>RustLib.init"
participant Bridge as "flutter_rust_bridge 运行时"
participant FRBRust as "frb_generated.rs<br/>wire__* 桩"
participant Api as "api/* 模块"
Dart->>FRBDart : 调用 init()
FRBDart->>Bridge : 初始化桥接与平台库
Note over Bridge : 加载 cdylib/staticlib
Dart->>FRBDart : 调用 API如 greet / read_dir_once
FRBDart->>Bridge : 序列化参数并发起调用
Bridge->>FRBRust : 进入 wire__* 桩
FRBRust->>Api : 调用具体实现sync/async
Api-->>FRBRust : 返回结果或错误
FRBRust-->>Bridge : 反序列化为 Dart 类型
Bridge-->>FRBDart : 返回给 Dart
FRBDart-->>Dart : 完成调用
```

**图表来源** 
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [frb_generated.rs:81-148](file://rust/src/frb_generated.rs#L81-L148)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)

## 详细组件分析

### 模块组织与 pub mod 暴露
- 顶层 `lib.rs` 使用 `pub mod api;` 暴露对外 API 聚合层；内部模块使用 `pub(crate)` 限定在 crate 内可见，避免意外暴露给 FFI。
- `api/mod.rs` 仅通过 `pub mod fs;` 与 `pub mod simple;` 暴露两个子模块，形成清晰的对外边界。
- 这种“对外聚合 + 内部隔离”的组织方式有助于控制 FFI 暴露面，降低维护成本。

```mermaid
graph LR
L["lib.rs"] --> M["api/mod.rs"]
M --> F["api/fs.rs"]
M --> S["api/simple.rs"]
L --> C["core/mod.rs"]
C --> E["core/error.rs"]
C --> P["core/paths.rs"]
```

**图表来源** 
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [core/mod.rs:1-3](file://rust/src/core/mod.rs#L1-L3)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)

### 初始化流程与 API 注册机制
- `api/simple.rs` 中的 `init_app` 使用 `#[flutter_rust_bridge::frb(init)]` 标记，作为应用级初始化入口。
- Dart 侧 `RustLib::init` 负责初始化 flutter_rust_bridge，并在需要时触发 Rust 侧的 `init_app`。
- 所有带 `#[frb(...)]` 的公开函数会被 flutter_rust_bridge 扫描并生成对应的 FFI 桩（见 `frb_generated.rs`），从而完成 API 注册。

```mermaid
flowchart TD
Start(["应用启动"]) --> InitDart["Dart 调用 RustLib.init()"]
InitDart --> LoadLib["加载 Rust 动态库"]
LoadLib --> CallInit["调用 Rust 侧 init_app()"]
CallInit --> SetupUtils["setup_default_user_utils()"]
SetupUtils --> Ready(["API 可用"])
```

**图表来源** 
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [frb_generated.rs:110-143](file://rust/src/frb_generated.rs#L110-L143)

**章节来源**
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [frb_generated.rs:110-143](file://rust/src/frb_generated.rs#L110-L143)

### 文件系统 API 处理逻辑
`api/fs.rs` 中的 `read_dir_once` 实现了目录懒加载：
- 自动过滤 `core/paths.rs` 中定义的忽略列表。
- 目录在前、文件在后，各自按大小写无关字典序排序。
- 单个条目读权限失败时跳过而不中断整个目录。
- 其他 API 包括路径存在性检查和文本头部读取，后者对请求大小进行硬上限保护。

```mermaid
flowchart TD
Entry(["read_dir_once(path)"]) --> ReadDir["读取目录项"]
ReadDir --> Filter{"是否被忽略?"}
Filter --> |是| Skip["跳过该条目"]
Filter --> |否| Meta["获取元数据(类型/大小/修改时间)"]
Meta --> Classify{"目录 or 文件?"}
Classify --> |目录| DirList["加入目录列表"]
Classify --> |文件| FileList["加入文件列表"]
DirList --> Sort["分别排序(大小写无关)"]
FileList --> Sort
Sort --> Merge["合并(目录在前, 文件在后)"]
Merge --> Return(["返回节点列表"])
Skip --> ReadDir
```

**图表来源** 
- [api/fs.rs:18-74](file://rust/src/api/fs.rs#L18-L74)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

**章节来源**
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

### 错误处理与 FFI 边界
- `core/error.rs` 定义了统一的 `IdeError` 枚举，并提供 `From<IdeError> for String` 转换，使 FFI 边界可以直接返回 `Result<T, String>`。
- 当前 FFI 边界采用 `Result<T, String>` 的错误传递方式，非 FFI 路径可使用更丰富的错误类型。

**章节来源**
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

## 依赖关系分析
- Cargo 配置指定 crate type 为 `cdylib` 与 `staticlib`，依赖 `flutter_rust_bridge`、`tokio`、`thiserror`。
- `api/fs.rs` 依赖 `core::paths` 的忽略规则；`api/simple.rs` 依赖 `flutter_rust_bridge` 的初始化工具。
- `frb_generated.rs` 由 flutter_rust_bridge 生成，负责将 Rust 函数映射为 FFI 桩，并调用具体实现。

```mermaid
graph TB
Cargo["Cargo.toml"] --> Lib["lib.rs"]
Lib --> ApiMod["api/mod.rs"]
ApiMod --> Fs["api/fs.rs"]
ApiMod --> Simple["api/simple.rs"]
Fs --> CorePaths["core/paths.rs"]
Simple --> FRB["flutter_rust_bridge"]
Gen["frb_generated.rs"] --> Fs
Gen --> Simple
```

**图表来源** 
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [frb_generated.rs:81-148](file://rust/src/frb_generated.rs#L81-L148)

**章节来源**
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [frb_generated.rs:81-148](file://rust/src/frb_generated.rs#L81-L148)

## 性能考量
- 同步 API（`#[frb(sync)]`）会阻塞调用方线程，适合轻量、快速返回的操作。例如 `greet` 与 `file_exists`。
- 异步 API（`#[frb(async)]`）适用于耗时操作，避免阻塞 UI 线程。当前仓库未展示异步 API 示例，但可通过相同注解暴露。
- 文件系统 API 对大文件读取做了硬上限保护（最大 1MB），防止误用导致内存压力。
- 目录遍历采用懒加载与忽略规则，减少不必要的 IO 与排序开销。

[本节为通用指导，不直接分析具体文件]

## 故障排查指南
- 若 FFI 调用失败，优先检查 `Result<T, String>` 的错误信息，确保错误从 `IdeError` 正确转换为字符串。
- 若目录遍历异常，确认路径是否存在且为目录，并检查忽略规则是否正确过滤了目标名称。
- 若初始化未生效，确认 Dart 侧已调用 `RustLib::init`，且 Rust 侧 `init_app` 已被生成并调用。

**章节来源**
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)

## 结论
本项目通过 `pub mod` 明确划分对外 API 与内部实现，结合 flutter_rust_bridge 的 `#[frb(sync)]`、`#[frb(async)]`、`#[frb(init)]` 注解完成 API 暴露与初始化。错误处理采用 `Result<T, String>` 与 `IdeError` 的统一转换，保证 FFI 边界的简洁与一致性。模块组织遵循“对外聚合、内部隔离”的原则，命名清晰、职责单一，便于扩展与维护。

[本节为总结，不直接分析具体文件]

## 附录：新增 API 步骤与最佳实践
- 选择合适的作用域：
  - 若需暴露给 Dart，放在 `api/` 下并通过 `api/mod.rs` 使用 `pub mod` 暴露。
  - 若仅为内部使用，放在 `core/` 或其他内部模块并使用 `pub(crate)`。
- 定义函数并添加注解：
  - 同步 API：使用 `#[frb(sync)]`。
  - 异步 API：使用 `#[frb(async)]`。
  - 初始化：使用 `#[frb(init)]`。
- 错误处理：
  - 优先返回 `Result<T, String>`，内部可使用 `IdeError` 并转换为字符串。
- 生成与集成：
  - 重新构建后，flutter_rust_bridge 会在 `frb_generated.rs` 与 `frb_generated.dart` 中生成对应桩与绑定。
  - Dart 侧通过 `RustLib::init` 初始化后即可调用新 API。
- 测试与文档：
  - 为新增 API 添加单元测试，覆盖正常路径与错误路径。
  - 在函数注释中说明行为、约束与性能注意事项。

**章节来源**
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)
- [frb_generated.rs:81-148](file://rust/src/frb_generated.rs#L81-L148)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)