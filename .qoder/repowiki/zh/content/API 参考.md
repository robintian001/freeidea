# API 参考

<cite>
**本文引用的文件**
- [rust/src/api/fs.rs](file://rust/src/api/fs.rs)
- [rust/src/api/simple.rs](file://rust/src/api/simple.rs)
- [rust/src/api/mod.rs](file://rust/src/api/mod.rs)
- [rust/src/core/paths.rs](file://rust/src/core/paths.rs)
- [rust/src/frb_generated.rs](file://rust/src/frb_generated.rs)
- [lib/src/rust/frb_generated.dart](file://lib/src/rust/frb_generated.dart)
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能注意事项](#性能注意事项)
8. [故障诊断与错误码](#故障诊断与错误码)
9. [版本兼容性与迁移指南](#版本兼容性与迁移指南)
10. [结论](#结论)

## 简介
本 API 参考文档面向使用 Flutter + Rust（通过 flutter_rust_bridge）的开发者，系统性说明以下公开 FFI 接口：
- 文件系统接口：readDirOnce、fileExists、readTextHead
- 简单模板接口：init_app、greet（对应 simple.rs 中的 greet 与 init_app）
同时给出 Dart 侧生成的绑定类型、调用方式、异常处理、最佳实践、性能要点和迁移建议。

## 项目结构
Rust 侧 API 位于 rust/src/api 下，分为 fs.rs 与 simple.rs；Dart 侧由 flutter_rust_bridge 自动生成到 lib/src/rust。

```mermaid
graph TB
subgraph "Rust"
A["api/fs.rs"]
B["api/simple.rs"]
C["core/paths.rs"]
D["frb_generated.rs"]
end
subgraph "Dart"
E["lib/src/rust/frb_generated.dart"]
end
A --> C
A --> D
B --> D
D --> E
```

图表来源
- [rust/src/api/fs.rs:1-95](file://rust/src/api/fs.rs#L1-L95)
- [rust/src/api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [rust/src/core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [rust/src/frb_generated.rs:1-486](file://rust/src/frb_generated.rs#L1-L486)
- [lib/src/rust/frb_generated.dart:1-458](file://lib/src/rust/frb_generated.dart#L1-L458)

章节来源
- [rust/src/api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 核心组件
- 文件系统 API（fs.rs）
  - read_dir_once(path): 读取指定目录的第一层子项，返回 FileNode 列表
  - file_exists(path): 判断路径是否存在
  - read_text_head(path, max_bytes): 读取文本前 N 字节，UTF-8 非法字节替换为 U+FFFD
- 简单模板 API（simple.rs）
  - greet(name): 返回问候字符串
  - init_app(): 初始化应用（默认用户工具）

章节来源
- [rust/src/api/fs.rs:18-95](file://rust/src/api/fs.rs#L18-L95)
- [rust/src/api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

## 架构总览
Flutter 通过 RustLibApi 调用 Rust 函数，底层由 frb_generated.rs 进行序列化、分发与结果回传。

```mermaid
sequenceDiagram
participant App as "应用代码"
participant DartAPI as "RustLibApi<br/>frb_generated.dart"
participant Wire as "Wire 层<br/>frb_generated.rs"
participant RustFS as "fs.rs"
participant RustSimple as "simple.rs"
App->>DartAPI : crateApiFsReadDirOnce(path)
DartAPI->>Wire : pdeCallFfi(funcId=4, args=[path])
Wire->>RustFS : read_dir_once(path)
RustFS-->>Wire : Result<Vec<FileNode>, String>
Wire-->>DartAPI : List<FileNode> 或 Error(String)
DartAPI-->>App : List<FileNode> 或抛出异常
App->>DartAPI : crateApiSimpleGreet(name)
DartAPI->>Wire : pdeCallFfi(funcId=2, args=[name])
Wire->>RustSimple : greet(name)
RustSimple-->>Wire : String
Wire-->>DartAPI : String
DartAPI-->>App : String
App->>DartAPI : crateApiSimpleInitApp()
DartAPI->>Wire : pdeCallFfi(funcId=3)
Wire->>RustSimple : init_app()
RustSimple-->>Wire : ()
Wire-->>DartAPI : void
DartAPI-->>App : Future<void>
```

图表来源
- [lib/src/rust/frb_generated.dart:84-224](file://lib/src/rust/frb_generated.dart#L84-L224)
- [rust/src/frb_generated.rs:50-204](file://rust/src/frb_generated.rs#L50-L204)
- [rust/src/api/fs.rs:18-95](file://rust/src/api/fs.rs#L18-L95)
- [rust/src/api/simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

## 详细组件分析

### 文件系统 API（fs.rs）

#### 数据结构：FileNode
- name: 文件名
- path: 完整路径
- is_dir: 是否为目录
- size: 文件大小（字节）
- modified_ms: 修改时间（毫秒，Unix 纪元）

```mermaid
classDiagram
class FileNode {
+string name
+string path
+bool is_dir
+u64 size
+i64 modified_ms
}
```

图表来源
- [rust/src/api/fs.rs:5-16](file://rust/src/api/fs.rs#L5-L16)

#### 方法：read_dir_once(path) -> Result<Vec<FileNode>, String>
- 功能
  - 读取指定目录的第一层子项（懒加载）
  - 自动过滤 paths::IGNORED 中列出的名称（如 .git、target、build 等）
  - 目录在前、文件在后，各自按大小写无关字典序排序
  - 单个条目读权限失败时跳过而不中断整个目录
- 参数
  - path: 目录路径（String）
- 返回值
  - Ok(Vec<FileNode>): 成功时的节点列表
  - Err(String): 失败时的错误信息
- 异常处理
  - 路径不存在或非目录：返回错误
  - 单个条目元数据读取失败：跳过该条目
- 复杂度
  - 时间：O(n log n)（排序），n 为条目数
  - 空间：O(n)

```mermaid
flowchart TD
Start(["进入 read_dir_once"]) --> ReadDir["读取目录 entries"]
ReadDir --> FilterIgnored{"是否被忽略?"}
FilterIgnored --> |是| Skip["跳过该条目"]
FilterIgnored --> |否| GetMeta["获取文件类型/元数据"]
GetMeta --> BuildNode["构建 FileNode"]
BuildNode --> Classify{"目录 or 文件?"}
Classify --> |目录| DirList["加入 dirs 列表"]
Classify --> |文件| FileList["加入 files 列表"]
DirList --> SortDirs["dirs 按名称排序"]
FileList --> SortFiles["files 按名称排序"]
SortDirs --> Merge["合并 dirs + files"]
SortFiles --> Merge
Merge --> ReturnOk["返回 Ok(Vec<FileNode>)"]
ReadDir --> |IO 错误| ReturnErr["返回 Err(String)"]
Skip --> ReadDir
```

图表来源
- [rust/src/api/fs.rs:18-74](file://rust/src/api/fs.rs#L18-L74)
- [rust/src/core/paths.rs:1-22](file://rust/src/core/paths.rs#L1-L22)

章节来源
- [rust/src/api/fs.rs:18-74](file://rust/src/api/fs.rs#L18-L74)
- [rust/src/core/paths.rs:1-22](file://rust/src/core/paths.rs#L1-L22)

#### 方法：file_exists(path) -> bool
- 功能：判断路径是否存在（文件或目录）
- 参数：path（String）
- 返回值：存在返回 true，否则 false

章节来源
- [rust/src/api/fs.rs:76-80](file://rust/src/api/fs.rs#L76-L80)

#### 方法：read_text_head(path, max_bytes) -> Result<String, String>
- 功能：读取文本文件前 max_bytes 字节；UTF-8 非法字节替换为 U+FFFD
- 参数
  - path: 文件路径（String）
  - max_bytes: 最大读取字节数（u32），内部上限 1MB
- 返回值
  - Ok(String): 成功时的文本内容
  - Err(String): 失败时的错误信息
- 异常处理
  - 打开文件失败：返回错误
  - 读取失败：返回错误
- 复杂度
  - 时间：O(min(max_bytes, 1MB))
  - 空间：O(min(max_bytes, 1MB))

章节来源
- [rust/src/api/fs.rs:82-95](file://rust/src/api/fs.rs#L82-L95)

### 简单模板 API（simple.rs）

#### 方法：greet(name) -> String
- 功能：返回问候字符串
- 参数：name（String）
- 返回值：问候字符串

章节来源
- [rust/src/api/simple.rs:1-4](file://rust/src/api/simple.rs#L1-L4)

#### 方法：init_app() -> ()
- 功能：初始化应用（默认用户工具）
- 参数：无
- 返回值：无

章节来源
- [rust/src/api/simple.rs:6-10](file://rust/src/api/simple.rs#L6-L10)

### Dart 侧生成的绑定接口与类型定义

- 入口类：RustLib
  - init(): 初始化 flutter_rust_bridge
  - executeRustInitializers(): 自动调用 Rust 侧 init_app
- API 抽象：RustLibApi
  - crateApiFsFileExists(path): bool
  - crateApiSimpleGreet(name): String
  - crateApiSimpleInitApp(): Future<void>
  - crateApiFsReadDirOnce(path): List<FileNode>
  - crateApiFsReadTextHead(path, maxBytes): String
- 实现类：RustLibApiImpl
  - 封装 SseCodec/SseSerializer 编解码与 pdeCallFfi 调用
- 数据类型：FileNode
  - name: String
  - path: String
  - isDir: bool
  - size: BigInt
  - modifiedMs: PlatformInt64

```mermaid
classDiagram
class RustLib {
+init()
+executeRustInitializers()
}
class RustLibApi {
<<abstract>>
+crateApiFsFileExists(path) bool
+crateApiSimpleGreet(name) String
+crateApiSimpleInitApp() Future~void~
+crateApiFsReadDirOnce(path) FileNode[]
+crateApiFsReadTextHead(path, maxBytes) String
}
class RustLibApiImpl {
+crateApiFsFileExists(path) bool
+crateApiSimpleGreet(name) String
+crateApiSimpleInitApp() Future~void~
+crateApiFsReadDirOnce(path) FileNode[]
+crateApiFsReadTextHead(path, maxBytes) String
}
class FileNode {
+String name
+String path
+bool isDir
+BigInt size
+PlatformInt64 modifiedMs
}
RustLib ..> RustLibApi : "提供"
RustLibApi <|.. RustLibApiImpl : "实现"
RustLibApiImpl --> FileNode : "返回"
```

图表来源
- [lib/src/rust/frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)
- [lib/src/rust/frb_generated.dart:96-224](file://lib/src/rust/frb_generated.dart#L96-L224)

章节来源
- [lib/src/rust/frb_generated.dart:18-94](file://lib/src/rust/frb_generated.dart#L18-L94)
- [lib/src/rust/frb_generated.dart:96-224](file://lib/src/rust/frb_generated.dart#L96-L224)

## 依赖关系分析
- Rust 侧
  - fs.rs 依赖 core/paths.rs 的 IGNORED 规则与 is_ignored 判断
  - frb_generated.rs 负责所有 wire 函数的序列化、反序列化和分发
- Dart 侧
  - frb_generated.dart 生成 RustLibApi 与 RustLibApiImpl，统一编解码与调用
- 外部库
  - 默认外部库 stem 为 rust_lib_freeidea，ioDirectory 为 rust/target/release/

```mermaid
graph LR
FS["fs.rs"] --> PATHS["core/paths.rs"]
SIMPLE["simple.rs"] --> GENRS["frb_generated.rs"]
FS --> GENRS
GENRS --> GENDART["lib/src/rust/frb_generated.dart"]
```

图表来源
- [rust/src/api/fs.rs:1-95](file://rust/src/api/fs.rs#L1-L95)
- [rust/src/core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [rust/src/frb_generated.rs:1-486](file://rust/src/frb_generated.rs#L1-L486)
- [lib/src/rust/frb_generated.dart:1-458](file://lib/src/rust/frb_generated.dart#L1-L458)

章节来源
- [rust/src/api/fs.rs:1-95](file://rust/src/api/fs.rs#L1-L95)
- [rust/src/core/paths.rs:1-42](file://rust/src/core/paths.rs#L1-L42)
- [rust/src/frb_generated.rs:1-486](file://rust/src/frb_generated.rs#L1-L486)
- [lib/src/rust/frb_generated.dart:1-458](file://lib/src/rust/frb_generated.dart#L1-L458)

## 性能注意事项
- read_dir_once
  - 仅读取第一层，避免递归整树
  - 目录与文件分别排序后合并，整体 O(n log n)
  - 单条目权限失败不中断，提升鲁棒性
- read_text_head
  - 硬上限 1MB，防止误用导致内存暴涨
  - UTF-8 非法字节替换为 U+FFFD，保证字符串安全
- 编解码
  - 使用 SseCodec 进行高效序列化/反序列化
  - 大对象（如 FileNode 列表）注意批量传输成本

[本节为通用指导，不直接分析具体文件]

## 故障诊断与错误码

### 常见错误与原因
- read_dir_once
  - 路径不存在或非目录：返回错误字符串
  - 单条目权限不足：跳过该条目，不影响其他条目
- read_text_head
  - 打开文件失败：返回错误字符串
  - 读取失败：返回错误字符串
- greet / init_app
  - 通常不会返回错误；若初始化失败，检查外部库加载与路径配置

### 错误码对照表
- 由于当前 Rust 侧以 Result<T, String> 返回错误，未定义数字错误码
- 错误信息格式示例
  - read_dir_once: "read_dir({path}): {error}"
  - read_text_head: "open({path}): {error}" 或 "read: {error}"

### 排查步骤
- 确认路径有效且具备读权限
- 对 read_text_head，确保 max_bytes 合理（不超过 1MB）
- 检查 Rust 侧日志与 Dart 侧异常堆栈
- 验证外部库加载配置（stem、ioDirectory）

章节来源
- [rust/src/api/fs.rs:24-95](file://rust/src/api/fs.rs#L24-L95)
- [lib/src/rust/frb_generated.dart:104-224](file://lib/src/rust/frb_generated.dart#L104-L224)

## 版本兼容性与迁移指南

### 版本信息
- flutter_rust_bridge 代码生成版本：2.13.0
- Rust 侧常量：FLUTTER_RUST_BRIDGE_CODEGEN_VERSION = "2.13.0"
- Dart 侧常量：codegenVersion = "2.13.0"

### 兼容性要点
- 保持 Rust 与 Dart 两侧代码生成版本一致
- 升级 flutter_rust_bridge 时需重新生成 frb_generated.* 文件
- 外部库名称与路径配置需保持一致（stem、ioDirectory）

### 迁移建议
- 新增 API 时，在 rust/src/api 下添加模块并在 mod.rs 中导出
- 重新运行代码生成，更新 lib/src/rust 下的 Dart 绑定
- 检查 funcId 映射与编解码逻辑是否匹配
- 对现有 API 的参数或返回值变更，需同步更新测试用例

章节来源
- [rust/src/frb_generated.rs:41-42](file://rust/src/frb_generated.rs#L41-L42)
- [lib/src/rust/frb_generated.dart:70-81](file://lib/src/rust/frb_generated.dart#L70-L81)
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 结论
本文档系统梳理了 Rust 侧文件系统与简单模板 API 的公开接口、Dart 侧生成的绑定类型与调用方式、异常处理策略、性能特性以及版本兼容性。建议在集成过程中严格遵循懒加载与限流策略，确保跨语言调用的稳定性与可维护性。