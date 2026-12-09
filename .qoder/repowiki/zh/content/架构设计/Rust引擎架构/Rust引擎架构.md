# Rust引擎架构

<cite>
**本文档引用的文件**
- [lib.rs](file://rust/src/lib.rs)
- [Cargo.toml](file://rust/Cargo.toml)
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
- [api/mod.rs](file://rust/src/api/mod.rs)
- [api/fs.rs](file://rust/src/api/fs.rs)
- [api/simple.rs](file://rust/src/api/simple.rs)
- [core/mod.rs](file://rust/src/core/mod.rs)
- [core/error.rs](file://rust/src/core/error.rs)
- [core/paths.rs](file://rust/src/core/paths.rs)
- [frb_generated.dart](file://lib/src/rust/frb_generated.dart)
- [fs.dart](file://lib/src/rust/api/fs.dart)
- [simple.dart](file://lib/src/rust/api/simple.dart)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖分析](#依赖分析)
7. [性能考虑](#性能考虑)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录](#附录)

## 简介
本文件为 FreeIDEA 的 Rust 引擎架构文档，聚焦以下主题：
- Rust 核心模块的组织方式与职责边界
- FFI API 暴露机制与 flutter_rust_bridge 集成
- 同步/异步调用策略、内存管理与错误传递
- 模块化设计原则、扩展点设计与未来规划
- 引擎架构图与 FFI 通信流程图

该引擎以 Rust crate rust_lib_freeidea 为核心，通过 flutter_rust_bridge 将能力暴露给 Flutter/Dart 层。当前已实现文件系统访问（懒加载目录树、文本预览）等基础能力，并为后续 PSI、索引、终端、运行配置、插件等模块预留了清晰的扩展点。

## 项目结构
Rust 侧采用“单一 crate + 分层模块”的组织方式：
- 顶层 lib.rs 声明对外暴露的 api 模块与内部私有模块
- api 模块是唯一通过 flutter_rust_bridge 暴露给 Dart 的入口
- core 提供通用基础设施（路径忽略规则、错误类型），不进入 FFI
- buffer、psi、index、lang、vcs、terminal、run、plugin 等为后续功能预留模块

```mermaid
graph TB
subgraph "Rust Crate"
L["lib.rs"]
A["api/"]
C["core/"]
B["buffer/"]
P["psi/"]
I["index/"]
G["lang/"]
V["vcs/"]
T["terminal/"]
R["run/"]
PL["plugin/"]
end
subgraph "Dart 侧"
DGen["frb_generated.dart"]
DFs["api/fs.dart"]
DSimp["api/simple.dart"]
end
L --> A
L --> C
L --> B
L --> P
L --> I
L --> G
L --> V
L --> T
L --> R
L --> PL
A --> C
DGen --> DFs
DGen --> DSimp
```

图表来源
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [core/mod.rs:1-3](file://rust/src/core/mod.rs#L1-L3)
- [frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)

章节来源
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 核心组件
- Rust 库与构建
  - crate 名称：rust_lib_freeidea
  - 输出类型：cdylib、staticlib，便于各平台 Runner 链接
  - 关键依赖：flutter_rust_bridge、tokio（RT、宏、sync、fs）、thiserror
- FFI 暴露入口
  - 唯一暴露模块：crate::api
  - 子模块：fs（文件系统）、simple（示例与初始化）
- 公共数据结构
  - FileNode：供前端懒加载的文件/目录节点
- 内部基础设施
  - core::paths：统一忽略规则（.git、target、build 等）
  - core::error：统一错误类型 IdeError，并支持转换为 String 用于 FFI

章节来源
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

## 架构总览
下图展示了从 Dart 到 Rust 的完整调用链路，包括初始化、同步调用、错误返回与资源释放。

```mermaid
sequenceDiagram
participant App as "Flutter 应用"
participant FRB as "frb_generated.dart"
participant FS as "api/fs.dart"
participant RustFS as "api/fs.rs"
participant Paths as "core/paths.rs"
App->>FRB : 调用 RustLib.init()
FRB-->>App : 初始化完成
App->>FS : readDirOnce(path)
FS->>FRB : crateApiFsReadDirOnce(path)
FRB->>RustFS : read_dir_once(path)
RustFS->>Paths : is_ignored(name)
Paths-->>RustFS : bool
RustFS-->>FRB : Result<Vec<FileNode>, String>
FRB-->>FS : List<FileNode>
FS-->>App : 返回节点列表
Note over RustFS,Paths : 过滤忽略项、排序、懒加载
```

图表来源
- [frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)
- [fs.dart:1-66](file://lib/src/rust/api/fs.dart#L1-L66)
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

## 详细组件分析

### FFI 暴露与 flutter_rust_bridge 集成
- 配置
  - rust_input 指向 crate::api，确保只有 api 模块被暴露
  - dart_output 指定生成的 Dart 代码位置
- 生成产物
  - frb_generated.dart 提供 RustLib 单例、init/dispose、API 抽象
  - api/*.dart 为每个 Rust 函数生成便捷方法
- 初始化流程
  - Dart 侧调用 RustLib.init()，触发 executeRustInitializers()
  - Rust 侧 init_app 设置默认用户工具

```mermaid
flowchart TD
Start(["Dart 启动"]) --> Init["RustLib.init()"]
Init --> ExecInit["executeRustInitializers()"]
ExecInit --> RustInit["init_app()"]
RustInit --> Ready(["FFI 就绪"])
```

图表来源
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)
- [frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

章节来源
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)
- [frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)
- [api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

### 文件系统 API（懒加载目录树与文本预览）
- 数据模型
  - FileNode：name、path、is_dir、size、modified_ms
- 主要接口
  - read_dir_once：读取第一层子项，自动过滤忽略项，目录在前、文件在后，按大小写无关字典序排序
  - file_exists：判断路径是否存在
  - read_text_head：读取前 N 字节，UTF-8 非法字节替换为 U+FFFD，最大限制 1MB
- 错误处理
  - 使用 Result<T, String> 在 FFI 边界返回错误字符串
  - 内部可结合 thiserror 的错误类型进行包装（见 core::error）

```mermaid
classDiagram
class FileNode {
+string name
+string path
+bool is_dir
+u64 size
+i64 modified_ms
}
class FsApi {
+read_dir_once(path) Result~Vec~FileNode~~, String~~
+file_exists(path) bool
+read_text_head(path, max_bytes) Result~String~, String~~
}
class Paths {
+IGNORED : &str[]
+is_ignored(name) bool
}
FsApi --> FileNode : "返回"
FsApi --> Paths : "使用忽略规则"
```

图表来源
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

章节来源
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

### 错误体系与传递机制
- 内部错误类型
  - IdeError：Io、Wrapped{context, reason}、Other(String)
  - 提供 wrap 辅助构造上下文化错误
- FFI 边界
  - 当前 FFI 使用 Result<T, String>，通过 From<IdeError> for String 转换
  - 上层可在非 FFI 路径使用强类型错误，逐步收敛到统一的错误语义

```mermaid
flowchart TD
Entry(["业务逻辑"]) --> TryOp{"操作成功?"}
TryOp --> |是| Ok["返回结果"]
TryOp --> |否| Wrap["IdeError::wrap(context, reason)"]
Wrap --> ToStr["impl From<IdeError> for String"]
ToStr --> FFI["Result<T, String> 跨边界"]
FFI --> Dart["Dart 侧解析错误信息"]
```

图表来源
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

章节来源
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

### 同步/异步调用策略
- 当前状态
  - 所有 FFI 函数均标记为同步（#[frb(sync)]），简化演示与初期集成
- 未来策略
  - 对耗时 IO（大文件读取、索引构建、VCS 扫描）建议改为异步
  - 使用 tokio RT 在 Rust 侧执行阻塞 IO，并通过 flutter_rust_bridge 的异步通道回传结果
  - Dart 侧保持 await/future 风格，避免 UI 线程阻塞

[本节为概念性说明，不直接分析具体文件]

### 内存管理
- 数据拷贝与生命周期
  - FileNode 字段为 String/u64/i64，由 flutter_rust_bridge 负责序列化/反序列化
  - 大文本读取通过 read_text_head 限制上限（1MB），防止内存膨胀
- 优化建议
  - 对超大文件采用流式读取或分块传输
  - 在 Rust 侧复用缓冲区，减少分配次数
  - 在 Dart 侧及时释放不再使用的对象引用

[本节为概念性说明，不直接分析具体文件]

### 模块化设计原则与扩展点
- 设计原则
  - 最小暴露面：仅 api 模块暴露给 FFI
  - 高内聚低耦合：core 提供共享基础设施，业务模块独立演进
  - 清晰边界：FFI 边界使用简单、稳定的数据类型
- 扩展点
  - buffer：文本缓冲与编辑操作
  - psi：tree-sitter AST 与 PSI 种子
  - index：全局符号索引（sled/sqlite）
  - lang：语言注册、grammar 加载、LSP 客户端抽象
  - vcs：git2 集成、diff、commit 面板数据源
  - terminal：portable-pty + Stream 回推
  - run：DAP 客户端、RunConfiguration
  - plugin：WASM / frb 子模块动态加载

章节来源
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)

## 依赖分析
- 外部依赖
  - flutter_rust_bridge：FFI 桥接与代码生成
  - tokio：多线程运行时、异步宏、同步原语、文件系统
  - thiserror：错误类型定义与 Display 实现
- 模块依赖
  - api 依赖 core（paths、error）
  - Dart 生成代码依赖 RustLib 实例与各 API 模块

```mermaid
graph LR
Cargo["Cargo.toml"] --> FRB["flutter_rust_bridge"]
Cargo --> Tokio["tokio"]
Cargo --> ThisErr["thiserror"]
Api["api/*"] --> Core["core/*"]
DartGen["frb_generated.dart"] --> ApiDart["api/*.dart"]
```

图表来源
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)

章节来源
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)

## 性能考虑
- 懒加载目录树
  - 只读取第一层，避免递归遍历整棵树
  - 过滤忽略项减少无效条目
- 文本预览
  - 限制最大读取字节数，防止 OOM
  - UTF-8 非法字节替换为占位符，保证可读性
- 排序与比较
  - 目录优先、文件在后；各自按大小写无关字典序排序
- 未来优化
  - 异步 IO 与背压控制
  - 增量更新与缓存策略
  - 批量读取与并行任务调度

[本节为概念性说明，不直接分析具体文件]

## 故障排查指南
- 常见问题
  - 路径不存在或非目录：read_dir_once 返回错误
  - 权限不足：单个条目跳过，不影响整体结果
  - 大文件请求超限：read_text_head 强制截断至 1MB
- 调试建议
  - 检查 ignore 规则是否命中预期
  - 确认 RustLib.init() 已调用且无异常
  - 在 Rust 侧添加日志或使用 thiserror 的上下文化错误定位问题

章节来源
- [api/fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [core/error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

## 结论
FreeIDEA 的 Rust 引擎以清晰的模块化与最小暴露面为基础，借助 flutter_rust_bridge 实现了稳定高效的 FFI 通信。当前文件系统能力已满足懒加载目录树与文本预览需求，并为后续 PSI、索引、终端、运行配置、插件等模块预留了扩展点。未来可通过异步化、流式 IO 与缓存策略进一步提升性能与用户体验。

[本节为总结性内容，不直接分析具体文件]

## 附录
- 快速上手
  - 在 Dart 侧调用 RustLib.init() 完成初始化
  - 使用 fs.dart 提供的便捷方法访问文件系统
- 扩展指引
  - 新增 FFI 接口时，仅在 api 模块中实现，并确保数据类型稳定
  - 复杂错误建议在 core::error 中定义，并在非 FFI 路径使用强类型错误

[本节为补充说明，不直接分析具体文件]