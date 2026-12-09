# Rust 引擎

<cite>
**本文档引用的文件**
- [lib.rs](file://rust/src/lib.rs)
- [api/mod.rs](file://rust/src/api/mod.rs)
- [fs.rs](file://rust/src/api/fs.rs)
- [simple.rs](file://rust/src/api/simple.rs)
- [paths.rs](file://rust/src/core/paths.rs)
- [error.rs](file://rust/src/core/error.rs)
- [Cargo.toml](file://rust/Cargo.toml)
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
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
本技术文档面向 Rust 引擎，聚焦 FFI API 设计原则、文件系统 API 实现与错误处理机制、路径处理与忽略规则、以及错误类型 IdeError 的设计和使用模式。文档同时给出 FFI 边界约定、性能优化策略和内存管理最佳实践，并提供可落地的测试用例指引。

## 项目结构
Rust 侧采用单一 crate 组织，通过 flutter_rust_bridge 暴露给 Dart 侧。FFI 入口模块为 `crate::api`，内部基础设施（core、buffer、psi、index、lang、vcs、terminal、run、plugin）不直接暴露给 Dart。

```mermaid
graph TB
A["Dart 应用"] --> B["Flutter Rust Bridge<br/>代码生成层"]
B --> C["Rust 库 rust_lib_freeidea"]
C --> D["API 模块<br/>api/fs.rs, api/simple.rs"]
C --> E["核心基础设施<br/>core/paths.rs, core/error.rs"]
C --> F["其他内部模块<br/>buffer, psi, index, lang, vcs, terminal, run, plugin"]
```

**图表来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 核心组件
- FFI API 模块：`api/fs.rs` 提供文件系统相关能力；`api/simple.rs` 提供示例同步调用与初始化。
- 核心基础设施：`core/paths.rs` 定义忽略规则；`core/error.rs` 定义通用错误类型 `IdeError`。
- 构建配置：`Cargo.toml` 声明 crate 类型与依赖；`flutter_rust_bridge.yaml` 指定输入输出路径。

关键职责划分：
- `api/*`：对外暴露的 FFI 函数与数据结构。
- `core/*`：内部工具与错误模型，不进入 FFI。
- 其他模块：未来扩展点（buffer、psi、index、lang、vcs、terminal、run、plugin）。

**章节来源**
- [fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [error.rs:1-30](file://rust/src/core/error.rs#L1-L30)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 架构总览
Rust 引擎通过 FFI 暴露少量稳定接口，Dart 侧由 flutter_rust_bridge 生成的绑定进行调用。同步调用用于轻量 IO 操作，异步调用预留于 tokio 运行时以支持耗时任务。

```mermaid
sequenceDiagram
participant Dart as "Dart 应用"
participant FRB as "Flutter Rust Bridge 生成层"
participant FS as "Rust API fs.rs"
participant Core as "核心 paths.rs / error.rs"
participant OS as "操作系统文件系统"
Dart->>FRB : 调用 read_dir_once(path)
FRB->>FS : 转发到 read_dir_once
FS->>OS : 读取目录项
FS->>Core : is_ignored(name)
Core-->>FS : 是否忽略
FS-->>FRB : Result<Vec<FileNode>, String>
FRB-->>Dart : 返回结果或错误字符串
```

**图表来源**
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)
- [paths.rs:19-22](file://rust/src/core/paths.rs#L19-L22)

## 详细组件分析

### FFI API 设计原则
- 同步/异步选择策略
  - 当前所有 FFI 函数使用同步标记，适合轻量 IO 与快速响应场景。
  - 对于耗时任务（如大文件扫描、索引构建），应引入异步模式并配合 tokio 运行时。
- Stream 桥接机制
  - 当前未暴露流式接口；未来可通过 flutter_rust_bridge 的流式能力将终端输出、日志等推送到 Dart。
- BufferId 传递模式
  - 当前未涉及 BufferId；未来在 buffer 模块中可使用整数句柄或对象标识跨语言传递，避免重复拷贝。

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)

### 文件系统 API 实现
- read_dir_once
  - 功能：读取目录第一层子项，过滤忽略项，目录在前、文件在后，按大小写无关字典序排序。
  - 错误处理：单个条目读权限失败时跳过；路径不存在或非目录时报错。
- file_exists
  - 功能：判断路径是否存在（文件或目录）。
- read_text_head
  - 功能：读取文本文件前 N 字节，UTF-8 非法字节替换为 U+FFFD；请求上限硬限制为 1MB。

```mermaid
flowchart TD
Start(["read_dir_once 入口"]) --> ReadDir["读取目录项"]
ReadDir --> ForEach{"遍历每个条目"}
ForEach --> |是| CheckIgnore{"名称是否被忽略?"}
CheckIgnore --> |是| Skip["跳过该条目"]
CheckIgnore --> |否| GetMeta["获取文件类型/元数据"]
GetMeta --> Classify{"是目录还是文件?"}
Classify --> |目录| PushDirs["加入目录列表"]
Classify --> |文件| PushFiles["加入文件列表"]
Skip --> ForEach
PushDirs --> Sort["分别排序后合并"]
PushFiles --> Sort
Sort --> End(["返回目录节点列表"])
```

**图表来源**
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)
- [paths.rs:19-22](file://rust/src/core/paths.rs#L19-L22)

**章节来源**
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)

### 路径处理与忽略规则
- 忽略规则常量：集中维护常见忽略目录/文件名（如 .git、target、build、node_modules 等）。
- is_ignored：基于 basename 精确匹配，简单高效。
- 扩展性：未来可叠加 `.gitignore` 规则。

```mermaid
flowchart TD
Name["传入名称 name"] --> Match{"是否在 IGNORED 列表中?"}
Match --> |是| Ignore["返回 true"]
Match --> |否| Keep["返回 false"]
```

**图表来源**
- [paths.rs:1-22](file://rust/src/core/paths.rs#L1-L22)

**章节来源**
- [paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)

### 错误类型 IdeError 的设计与使用模式
- 设计要点
  - 统一错误枚举，包含 IO 错误、包装上下文错误与其他错误。
  - 提供 wrap 方法构造带上下文的错误。
  - 实现 From<IdeError> for String，便于 FFI 边界转换为字符串错误。
- 使用模式
  - 非 FFI 路径优先使用 IdeError，携带上下文信息。
  - FFI 边界仍使用 Result<T, String>，通过转换自动适配。

```mermaid
classDiagram
class IdeError {
+Io(std : : io : : Error)
+Wrapped{context : String, reason : String}
+Other(String)
+wrap(context, reason) IdeError
}
class String {
+from(IdeError) String
}
IdeError --> String : "From 转换"
```

**图表来源**
- [error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

**章节来源**
- [error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

### FFI 边界约定
- 输入输出
  - 字符串参数使用 String，返回值使用 Result<T, String> 表示成功或错误消息。
- 同步调用
  - 当前所有 FFI 函数均为同步，确保简单可靠。
- 初始化
  - 提供 init_app 初始化钩子，加载默认用户工具。

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)

### 性能优化策略
- 读取头部的容量上限
  - read_text_head 对请求大小进行硬限制（1MB），防止误用导致内存暴涨。
- 排序与过滤
  - 先分类再排序，减少比较开销；忽略规则基于常量数组线性扫描，命中率高且常数小。
- 错误短路
  - 单条目失败跳过，避免整目录失败；路径错误尽早返回。

**章节来源**
- [fs.rs:82-95](file://rust/src/api/fs.rs#L82-L95)
- [paths.rs:1-22](file://rust/src/core/paths.rs#L1-L22)

### 内存管理最佳实践
- 避免大对象跨边界
  - 尽量传递 ID 或句柄，而非完整内容；当前 read_text_head 已限制最大读取量。
- 零拷贝优先
  - 使用视图或切片减少复制；String 从 UTF-8 转换时使用 lossy 保证健壮性。
- 资源释放
  - 文件句柄由 RAII 自动管理；避免手动持有长生命周期引用。

**章节来源**
- [fs.rs:82-95](file://rust/src/api/fs.rs#L82-L95)

### 实际 Rust 代码示例与测试用例
- 示例
  - 同步问候函数与初始化钩子位于 simple.rs。
- 测试用例
  - read_dir_once 的错误分支、忽略规则、排序行为、空目录、文件大小限制等。
  - file_exists 的真实文件系统匹配。
  - read_text_head 的截断与上限保护。

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [fs.rs:97-179](file://rust/src/api/fs.rs#L97-L179)

## 依赖关系分析
- 外部依赖
  - flutter_rust_bridge：FFI 桥接与代码生成。
  - tokio：异步运行时（当前未启用异步 FFI，但已声明特性）。
  - thiserror：错误类型派生与格式化。
  - tempfile（dev-dependencies）：单元测试临时目录。
- 模块依赖
  - api/fs.rs 依赖 core/paths.rs。
  - core/error.rs 独立，供内部模块复用。

```mermaid
graph LR
Cargo["Cargo.toml"] --> FRB["flutter_rust_bridge"]
Cargo --> Tokio["tokio"]
Cargo --> ThisErr["thiserror"]
FS["api/fs.rs"] --> Paths["core/paths.rs"]
FS --> Error["core/error.rs"]
```

**图表来源**
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [fs.rs:1-4](file://rust/src/api/fs.rs#L1-L4)
- [paths.rs:1-22](file://rust/src/core/paths.rs#L1-L22)
- [error.rs:1-30](file://rust/src/core/error.rs#L1-L30)

**章节来源**
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)

## 性能考量
- I/O 路径
  - 目录读取与元数据获取应尽量批量处理；当前实现逐条处理，适合懒加载场景。
- 字符串处理
  - 使用 lossy 转换避免崩溃；限制读取大小防止 OOM。
- 排序复杂度
  - 目录与文件分别排序后再合并，时间复杂度 O(n log n)，空间 O(n)。

[本节为通用指导，无需具体文件分析]

## 故障排查指南
- 常见问题
  - 路径不存在或非目录：read_dir_once 返回错误。
  - 忽略规则未生效：检查 basename 是否完全匹配。
  - 读取头部过大：超过 1MB 会被截断。
- 调试建议
  - 打印错误上下文；使用临时目录进行隔离测试。
  - 逐步验证忽略规则与排序逻辑。

**章节来源**
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)
- [paths.rs:19-22](file://rust/src/core/paths.rs#L19-L22)

## 结论
Rust 引擎通过稳定的 FFI 接口暴露文件系统能力，结合忽略规则与错误类型设计，提供了清晰、可扩展的基础设施。当前同步调用满足轻量 IO 需求，未来可引入异步与流式能力以支撑更复杂的场景。遵循本文的性能与内存管理建议，可进一步提升稳定性与效率。

[本节为总结，无需具体文件分析]

## 附录
- FFI 配置
  - 输入模块：crate::api
  - Rust 根目录：rust/
  - Dart 输出目录：lib/src/rust

**章节来源**
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)