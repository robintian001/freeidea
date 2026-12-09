# FFI API 设计

<cite>
**本文引用的文件**   
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
- [lib.rs](file://rust/src/lib.rs)
- [api/mod.rs](file://rust/src/api/mod.rs)
- [fs.rs](file://rust/src/api/fs.rs)
- [simple.rs](file://rust/src/api/simple.rs)
- [paths.rs](file://rust/src/core/paths.rs)
- [frb_generated.rs](file://rust/src/frb_generated.rs)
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
6. [依赖关系分析](#依赖关系分析)
7. [性能考量](#性能考量)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录](#附录)

## 简介
本技术文档聚焦于基于 flutter_rust_bridge 的 FFI API 设计与实现，覆盖配置、宏约定、类型映射、同步/异步调用策略、文件系统 API（readDirOnce、fileExists、readTextHead）的参数校验与错误处理、Stream 桥接与 BufferId 传递模式、内存管理与调试技巧。目标是帮助开发者在 Flutter 与 Rust 之间安全高效地构建跨语言接口。

## 项目结构
仓库采用“Rust 后端 + Flutter 前端”的双端协作模式：
- Rust 侧通过 #[frb] 宏暴露 API，由 flutter_rust_bridge 生成双向绑定代码。
- Dart 侧自动生成 API 封装类与方法，统一通过 RustLib 入口初始化并调用。

```mermaid
graph TB
subgraph "Dart 层"
D_Frb["lib/src/rust/frb_generated.dart<br/>RustLib 入口"]
D_FS_API["lib/src/rust/api/fs.dart<br/>FileNode / readDirOnce / fileExists / readTextHead"]
D_Simple_API["lib/src/rust/api/simple.dart<br/>greet"]
end
subgraph "Rust 层"
R_Lib["rust/src/lib.rs<br/>模块声明"]
R_API_Mod["rust/src/api/mod.rs<br/>API 模块聚合"]
R_FS["rust/src/api/fs.rs<br/>文件系统 API"]
R_SIMPLE["rust/src/api/simple.rs<br/>简单示例 API"]
R_CORE_PATHS["rust/src/core/paths.rs<br/>忽略规则"]
R_GEN["rust/src/frb_generated.rs<br/>FFI 桩代码"]
end
D_Frb --> D_FS_API
D_Frb --> D_Simple_API
D_FS_API --> R_GEN
D_Simple_API --> R_GEN
R_GEN --> R_FS
R_GEN --> R_SIMPLE
R_FS --> R_CORE_PATHS
R_Lib --> R_API_Mod
R_API_Mod --> R_FS
R_API_Mod --> R_SIMPLE
```

图表来源
- [frb_generated.dart:18-82](file://lib/src/rust/frb_generated.dart#L18-L82)
- [fs.dart:10-26](file://lib/src/rust/api/fs.dart#L10-L26)
- [simple.dart:10-12](file://lib/src/rust/api/simple.dart#L10-L12)
- [frb_generated.rs:36-46](file://rust/src/frb_generated.rs#L36-L46)
- [fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)

章节来源
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)

## 核心组件
- Flutter 入口与初始化
  - RustLib 提供 init/initMock/dispose 等生命周期方法，并在 executeRustInitializers 中自动调用 Rust 侧 init_app。
  - 默认外部库加载配置包含库名、IO 目录、Web 前缀等。
- Rust 侧 API 模块
  - api/fs.rs 定义文件系统相关 FFI 函数与数据结构 FileNode。
  - api/simple.rs 提供简单示例 greet 和 init_app。
- 生成代码
  - rust/src/frb_generated.rs 生成 wire 函数、编解码器、分发器。
  - lib/src/rust/frb_generated.dart 生成 Dart 侧 API 封装与编解码逻辑。

章节来源
- [frb_generated.dart:18-82](file://lib/src/rust/frb_generated.dart#L18-L82)
- [fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:36-46](file://rust/src/frb_generated.rs#L36-L46)

## 架构总览
下图展示从 Dart 到 Rust 的一次同步调用流程，包括序列化、FFI 分发、反序列化和结果返回。

```mermaid
sequenceDiagram
participant Caller as "Dart 调用方"
participant DartAPI as "Dart API 封装<br/>lib/src/rust/api/fs.dart"
participant RustLib as "RustLib<br/>lib/src/rust/frb_generated.dart"
participant Wire as "Wire 桩函数<br/>rust/src/frb_generated.rs"
participant FS as "Rust API<br/>rust/src/api/fs.rs"
participant Paths as "路径规则<br/>rust/src/core/paths.rs"
Caller->>DartAPI : 调用 readDirOnce(path)
DartAPI->>RustLib : crateApiFsReadDirOnce(path)
RustLib->>Wire : pdeCallFfi(funcId=4, 参数)
Wire->>FS : read_dir_once(path)
FS->>Paths : is_ignored(name)
Paths-->>FS : bool
FS-->>Wire : Result<Vec<FileNode>, String>
Wire-->>RustLib : 反序列化结果
RustLib-->>DartAPI : List<FileNode>
DartAPI-->>Caller : 返回节点列表
```

图表来源
- [fs.dart:15-26](file://lib/src/rust/api/fs.dart#L15-L26)
- [frb_generated.dart:177-195](file://lib/src/rust/frb_generated.dart#L177-L195)
- [frb_generated.rs:144-173](file://rust/src/frb_generated.rs#L144-L173)
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)
- [paths.rs:19-22](file://rust/src/core/paths.rs#L19-L22)

## 详细组件分析

### flutter_rust_bridge 配置与使用
- 配置文件 flutter_rust_bridge.yaml
  - rust_input 指定 Rust 输入 crate::api。
  - rust_root 指定 Rust 根目录。
  - dart_output 指定 Dart 生成输出目录。
- Dart 侧初始化
  - RustLib.init 负责加载外部库、设置 handler、执行 Rust 初始化（init_app）。
  - 默认 ExternalLibraryLoaderConfig 指定库名、IO 目录、Web 前缀等。

章节来源
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)
- [frb_generated.dart:18-82](file://lib/src/rust/frb_generated.dart#L18-L82)

### #[frb] 宏的作用与类型映射规则
- #[frb(sync)] 标记同步 FFI 函数，Dart 侧以阻塞方式调用，适合轻量 IO 或 CPU 密集任务。
- #[frb(init)] 标记应用初始化函数，Dart 侧在启动时自动调用。
- 类型映射
  - Rust String <-> Dart String（UTF-8 字节数组传输）。
  - Rust u32/u64/i64 <-> Dart int/BigInt/PlatformInt64。
  - Rust Vec<T> <-> Dart List<T>。
  - 自定义结构体（如 FileNode）按字段顺序编解码。

章节来源
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [fs.rs:9-16](file://rust/src/api/fs.rs#L9-L16)
- [frb_generated.rs:208-296](file://rust/src/frb_generated.rs#L208-L296)
- [frb_generated.dart:227-458](file://lib/src/rust/frb_generated.dart#L227-L458)

### 同步/异步调用的选择策略
- 同步调用
  - 适用于短耗时、无阻塞的操作，如 fileExists、readTextHead（带上限）、readDirOnce（单层）。
  - Dart 侧通过 SyncTask 包装，Rust 侧通过 wrap_sync 处理。
- 异步/普通调用
  - 适用于需要长时间运行或后台任务的场景，如 init_app。
  - Dart 侧通过 NormalTask 包装，Rust 侧通过 wrap_normal 处理。

章节来源
- [frb_generated.rs:50-79](file://rust/src/frb_generated.rs#L50-L79)
- [frb_generated.rs:110-143](file://rust/src/frb_generated.rs#L110-L143)
- [frb_generated.dart:104-172](file://lib/src/rust/frb_generated.dart#L104-L172)

### 文件系统 API 实现细节

#### readDirOnce
- 功能
  - 读取指定目录的第一层子项，过滤忽略规则，目录在前、文件在后，各自按大小写无关字典序排序。
- 参数验证
  - path 为 String；若不存在或非目录，底层 read_dir 失败，返回错误。
- 错误处理
  - 单个条目读权限失败时跳过而不中断整个目录。
- 性能优化
  - 仅读取第一层，避免递归整棵树。
  - 对 metadata 失败的情况回退为 size=0、modified_ms=0。

```mermaid
flowchart TD
Start(["进入 readDirOnce"]) --> ReadDir["读取目录 entries"]
ReadDir --> CheckPath{"路径有效?"}
CheckPath --> |否| ReturnErr["返回错误"]
CheckPath --> |是| Iterate["遍历 entries"]
Iterate --> FilterIgnored{"是否被忽略?"}
FilterIgnored --> |是| NextEntry["跳过该条目"]
FilterIgnored --> |否| GetMeta["获取文件类型与元数据"]
GetMeta --> BuildNode["构造 FileNode"]
BuildNode --> Classify{"目录还是文件?"}
Classify --> |目录| PushDirs["加入 dirs 列表"]
Classify --> |文件| PushFiles["加入 files 列表"]
PushDirs --> NextEntry
PushFiles --> NextEntry
NextEntry --> Iterate
Iterate --> Sort["dirs/files 分别排序"]
Sort --> Merge["合并 dirs + files"]
Merge --> ReturnOK["返回 Ok(Vec<FileNode>)"]
ReturnErr --> End(["结束"])
ReturnOK --> End
```

图表来源
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)
- [paths.rs:19-22](file://rust/src/core/paths.rs#L19-L22)

章节来源
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)
- [paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

#### fileExists
- 功能
  - 判断路径是否存在（文件或目录）。
- 参数验证
  - path 为 String；直接调用 Path::exists。
- 错误处理
  - 不抛错，返回布尔值。

章节来源
- [fs.rs:76-80](file://rust/src/api/fs.rs#L76-L80)

#### readTextHead
- 功能
  - 读取文本文件前 max_bytes 字节；UTF-8 非法字节按 U+FFFD 替换。
- 参数验证
  - max_bytes 会被限制到 1MB 硬上限，防止误用导致大内存分配。
- 错误处理
  - open/read 失败时返回错误信息。
- 性能优化
  - 预分配固定容量缓冲区，减少扩容开销。
  - 截断已读字节，避免多余拷贝。

章节来源
- [fs.rs:82-95](file://rust/src/api/fs.rs#L82-L95)

### Stream 桥接机制与 BufferId 传递模式
- Stream 桥接
  - flutter_rust_bridge 支持默认 StreamSinkCodec（SseCodec），用于流式数据传输。
  - 当需要长期运行的事件推送时，可使用 Normal 模式配合 MessagePort 进行消息通道通信。
- BufferId 传递模式
  - 对于大块二进制数据，建议将数据留在 Rust 侧，通过 BufferId（Opaque 对象）在 Dart 侧引用，按需拉取片段，降低跨边界拷贝成本。
  - 当前代码未直接使用 BufferId，但框架已提供 RustOpaqueMoi/RustAutoOpaqueMoi 默认实现，可在后续扩展中使用。

章节来源
- [frb_generated.rs:36-40](file://rust/src/frb_generated.rs#L36-L40)
- [frb_generated.rs:110-143](file://rust/src/frb_generated.rs#L110-L143)

### Rust 代码示例与最佳实践
- 定义 FFI 接口
  - 使用 #[frb(sync)] 或 #[frb(init)] 标注函数。
  - 返回值建议使用 Result<T, E> 以便传播错误。
- 处理复杂数据类型
  - 自定义结构体需可序列化/反序列化，字段顺序一致。
  - 使用 Vec<T> 表示集合，注意长度与元素类型。
- 错误传播
  - 在 Rust 侧返回 Err(String)，Dart 侧通过 decodeErrorData 解析错误字符串。

章节来源
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [fs.rs:9-16](file://rust/src/api/fs.rs#L9-L16)
- [frb_generated.rs:144-173](file://rust/src/frb_generated.rs#L144-L173)
- [frb_generated.dart:177-195](file://lib/src/rust/frb_generated.dart#L177-L195)

## 依赖关系分析
- Dart 侧依赖
  - frb_generated.dart 作为主入口，依赖 api/fs.dart 与 api/simple.dart。
- Rust 侧依赖
  - frb_generated.rs 依赖 api/fs.rs 与 api/simple.rs。
  - fs.rs 依赖 core/paths.rs 的忽略规则。

```mermaid
graph LR
D_Frb["Dart frb_generated.dart"] --> D_FS["Dart api/fs.dart"]
D_Frb --> D_Simple["Dart api/simple.dart"]
R_GEN["Rust frb_generated.rs"] --> R_FS["Rust api/fs.rs"]
R_GEN --> R_SIMPLE["Rust api/simple.rs"]
R_FS --> R_PATHS["Rust core/paths.rs"]
```

图表来源
- [frb_generated.dart:6-14](file://lib/src/rust/frb_generated.dart#L6-L14)
- [frb_generated.rs:30-46](file://rust/src/frb_generated.rs#L30-L46)
- [fs.rs:1-4](file://rust/src/api/fs.rs#L1-L4)
- [paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

章节来源
- [frb_generated.dart:6-14](file://lib/src/rust/frb_generated.dart#L6-L14)
- [frb_generated.rs:30-46](file://rust/src/frb_generated.rs#L30-L46)

## 性能考量
- 同步调用适合短耗时操作，避免阻塞 UI 线程过久。
- 对大文件读取使用 readTextHead 并限制最大字节数，防止内存溢出。
- 目录枚举仅读取第一层，结合忽略规则减少不必要 I/O。
- 使用 SseCodec 进行高效序列化，避免不必要的中间对象创建。

[本节为通用指导，无需具体文件引用]

## 故障排查指南
- 常见问题
  - 路径无效或非目录：readDirOnce 会返回错误，检查传入 path。
  - UTF-8 非法字节：readTextHead 使用 lossy 转换，可能出现替换字符，确认源文件编码。
  - 权限问题：单个条目读取失败会被跳过，不影响整体结果。
- 调试技巧
  - 查看生成的 wire 函数与编解码器，确认参数顺序与类型映射。
  - 使用 Rust 单元测试验证行为，如忽略规则、排序、截断等。

章节来源
- [fs.rs:97-178](file://rust/src/api/fs.rs#L97-L178)
- [frb_generated.rs:144-173](file://rust/src/frb_generated.rs#L144-L173)

## 结论
本项目通过 flutter_rust_bridge 实现了高效的 Flutter-Rust FFI 接口。文件系统 API 遵循懒加载、忽略规则、错误隔离与性能优化的原则。同步/异步调用策略清晰，类型映射规范，便于扩展与维护。建议在后续迭代中引入 Stream 与 BufferId 模式以进一步提升大数据传输效率。

[本节为总结性内容，无需具体文件引用]

## 附录
- FFI 边界约定
  - 所有公开 API 必须通过 #[frb] 宏暴露。
  - 错误通过 Result 传播，Dart 侧解析错误字符串。
- 内存管理最佳实践
  - 避免跨边界传递大块原始数据，优先使用 BufferId。
  - 合理设置缓冲区大小，防止内存峰值过高。
- 调试技巧
  - 启用日志与单元测试，覆盖边界条件。
  - 检查生成的 wire 函数与编解码器，确保一致性。

[本节为补充说明，无需具体文件引用]