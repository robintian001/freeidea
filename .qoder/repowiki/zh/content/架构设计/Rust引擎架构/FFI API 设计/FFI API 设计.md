# FFI API 设计

<cite>
**本文引用的文件**
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
- [lib.rs](file://rust/src/lib.rs)
- [api/mod.rs](file://rust/src/api/mod.rs)
- [fs.rs](file://rust/src/api/fs.rs)
- [simple.rs](file://rust/src/api/simple.rs)
- [frb_generated.rs](file://rust/src/frb_generated.rs)
- [Cargo.toml](file://rust/Cargo.toml)
- [pubspec.lock](file://pubspec.lock)
- [README.md](file://README.md)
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
本文件面向使用 flutter_rust_bridge 的 FFI API 设计与实现，聚焦以下主题：
- flutter_rust_bridge 的配置与代码生成流程
- API 暴露机制的设计原则（同步/异步、错误传递、类型映射）
- fs.rs 与 simple.rs 的具体实现示例
- API 版本管理与向后兼容性考虑
- API 调用最佳实践与性能优化建议

## 项目结构
Rust 侧通过 crate::api 作为对外暴露的边界，内部模块以 pub(crate) 隐藏。Dart 侧由 flutter_rust_bridge 自动生成绑定，并在应用启动时初始化 Rust 库。

```mermaid
graph TB
subgraph "Dart 层"
D_Init["RustLib.init()<br/>执行 Rust 初始化"]
D_API["RustLibApi<br/>Dart 端 API 抽象"]
end
subgraph "FFI 桥接层"
R_Gen["frb_generated.rs<br/>自动生成的 Wire/编解码/分发"]
end
subgraph "Rust 业务层"
R_ApiMod["api/mod.rs<br/>导出 fs, simple"]
R_Fs["api/fs.rs<br/>文件系统 API"]
R_Simple["api/simple.rs<br/>简单示例 API"]
end
D_Init --> R_Gen
D_API --> R_Gen
R_Gen --> R_ApiMod
R_ApiMod --> R_Fs
R_ApiMod --> R_Simple
```

**图表来源**
- [frb_generated.rs:306-333](file://rust/src/frb_generated.rs#L306-L333)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [api/mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [frb_generated.rs:306-333](file://rust/src/frb_generated.rs#L306-L333)

## 核心组件
- Flutter Rust Bridge 配置
  - rust_input 指定 crate::api 为生成入口
  - rust_root 指向 rust/
  - dart_output 指定 Dart 生成目录 lib/src/rust
- Rust 包配置
  - crate-type 包含 cdylib 与 staticlib，便于多平台集成
  - 依赖 flutter_rust_bridge =2.13.0，tokio 用于未来异步扩展
- Dart 侧生成入口
  - RustLib 负责加载外部库并执行 Rust 初始化
  - RustLibApi 暴露所有跨语言方法签名

**章节来源**
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [pubspec.lock:139-146](file://pubspec.lock#L139-L146)

## 架构总览
下图展示从 Dart 到 Rust 的完整调用路径，包括编解码、分发与返回结果。

```mermaid
sequenceDiagram
participant Dart as "Dart 应用"
participant RustLib as "RustLib (Dart)"
participant Wire as "Wire/编解码 (frb_generated.rs)"
participant Dispatcher as "pde_ffi_dispatcher_sync_impl"
participant FS as "api/fs.rs"
participant Simple as "api/simple.rs"
Dart->>RustLib : 调用 RustLibApi 方法
RustLib->>Wire : 序列化参数并发起 FFI 调用
Wire->>Dispatcher : 按 func_id 分发
alt 文件系统 API
Dispatcher->>FS : read_dir_once / file_exists / read_text_head
FS-->>Wire : Result<Vec<FileNode>, String> 或 bool/String
else 简单示例 API
Dispatcher->>Simple : greet / init_app
Simple-->>Wire : String / ()
end
Wire-->>RustLib : 反序列化为 Dart 类型
RustLib-->>Dart : 返回结果
```

**图表来源**
- [frb_generated.rs:306-333](file://rust/src/frb_generated.rs#L306-L333)
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

## 详细组件分析

### API 暴露机制与设计原则
- 暴露范围
  - 仅将 api 模块下的函数通过 #[frb(sync)] 暴露给 Dart
  - 其他内部模块（core、buffer、psi 等）保持 pub(crate)，不进入 FFI 边界
- 同步/异步策略
  - 当前所有 API 使用 #[frb(sync)]，适合轻量 IO 与快速计算
  - 对于耗时操作，应引入 tokio 并使用异步模式（当前已引入 tokio 特性，为后续 Stream/异步铺路）
- 错误传递
  - Rust 侧统一使用 Result<T, E>，E 为 String；Dart 侧接收后抛出异常
  - 对 IO 失败进行友好格式化，避免泄露底层细节
- 类型映射
  - String ↔ String
  - bool ↔ bool
  - u32/u64/i64 ↔ int
  - Vec<T> ↔ List<T>
  - 自定义结构体 FileNode 字段名在生成层做下划线转驼峰映射

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [fs.rs:23-95](file://rust/src/api/fs.rs#L23-L95)
- [frb_generated.rs:208-440](file://rust/src/frb_generated.rs#L208-L440)

### fs.rs 实现要点
- FileNode 结构体
  - name/path/is_dir/size/modified_ms 字段，供前端懒加载文件树
- read_dir_once
  - 过滤忽略项（如 .git/target/build），目录优先、大小写无关排序
  - 单条目权限失败跳过，不中断整个目录
- file_exists
  - 判断文件或目录是否存在
- read_text_head
  - 限制最大读取 1MB，UTF-8 非法字节替换为 U+FFFD

```mermaid
flowchart TD
Start(["read_dir_once(path)"]) --> ReadDir["读取目录条目"]
ReadDir --> Filter{"是否忽略?"}
Filter --> |是| Skip["跳过该条目"]
Filter --> |否| Meta["获取元数据(大小/修改时间)"]
Meta --> Classify{"是目录?"}
Classify --> |是| PushDirs["加入 dirs 列表"]
Classify --> |否| PushFiles["加入 files 列表"]
PushDirs --> Sort["dirs/files 分别按名称大小写无关排序"]
PushFiles --> Sort
Sort --> Merge["合并 dirs + files"]
Merge --> Return(["返回 FileNode 列表"])
```

**图表来源**
- [fs.rs:23-74](file://rust/src/api/fs.rs#L23-L74)

**章节来源**
- [fs.rs:1-179](file://rust/src/api/fs.rs#L1-L179)

### simple.rs 实现要点
- greet(name)
  - 同步返回问候字符串，用于演示基本同步调用
- init_app()
  - 初始化默认用户工具，应用启动时由 RustLib.executeRustInitializers 调用

```mermaid
sequenceDiagram
participant Dart as "Dart 应用"
participant RustLib as "RustLib"
participant Wire as "Wire"
participant Simple as "api/simple.rs"
Dart->>RustLib : executeRustInitializers()
RustLib->>Wire : 调用 crateApiSimpleInitApp()
Wire->>Simple : init_app()
Simple-->>Wire : ()
Wire-->>RustLib : 完成
```

**图表来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:110-143](file://rust/src/frb_generated.rs#L110-L143)

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

### API 版本管理与向后兼容性
- 代码生成版本
  - Rust 与 Dart 两端均记录 FLUTTER_RUST_BRIDGE_CODEGEN_VERSION 与内容哈希
  - Dart 侧 RustLib.codegenVersion 与 rustContentHash 用于校验一致性
- 向后兼容建议
  - 新增 API 时保持旧接口稳定，避免破坏性变更
  - 对输入参数增加上限与校验（如 read_text_head 的 max_bytes 上限）
  - 错误信息尽量稳定，避免频繁变动导致上层解析失败

**章节来源**
- [frb_generated.rs:36-42](file://rust/src/frb_generated.rs#L36-L42)
- [fs.rs:82-95](file://rust/src/api/fs.rs#L82-L95)

## 依赖关系分析
- Rust 依赖
  - flutter_rust_bridge =2.13.0：FFI 桥接与代码生成
  - tokio：异步运行时（为未来 Stream/异步 API 准备）
  - thiserror：统一错误类型（IDE 层）
- Dart 依赖
  - flutter_rust_bridge 2.13.0：Dart 侧绑定与运行时

```mermaid
graph LR
Cargo["rust/Cargo.toml"] --> FRB["flutter_rust_bridge =2.13.0"]
Cargo --> Tokio["tokio 1.x"]
Cargo --> ThisError["thiserror 1.x"]
Pubspec["pubspec.lock"] --> FRBDart["flutter_rust_bridge 2.13.0"]
```

**图表来源**
- [Cargo.toml:9-12](file://rust/Cargo.toml#L9-L12)
- [pubspec.lock:139-146](file://pubspec.lock#L139-L146)

**章节来源**
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [pubspec.lock:139-146](file://pubspec.lock#L139-L146)

## 性能考量
- 同步调用
  - 适用于轻量 IO 与快速计算，避免线程切换开销
- 大对象传输
  - 对大文本读取设置上限（如 1MB），防止内存暴涨
- 懒加载
  - 文件树采用懒加载，只读取当前层级，减少一次性递归开销
- 异步规划
  - 已引入 tokio，未来可将耗时 IO 迁移至异步模式，提升并发能力

[本节为通用指导，无需具体文件引用]

## 故障排查指南
- 常见错误
  - 路径不存在或非目录：read_dir_once 返回错误
  - 权限不足：单条目跳过，不影响整体结果
  - UTF-8 非法字节：read_text_head 替换为 U+FFFD
- 调试建议
  - 检查 Rust 与 Dart 的 flutter_rust_bridge 版本一致
  - 确认 Rust 库加载成功（RustLib.kDefaultExternalLibraryLoaderConfig）
  - 查看日志中的 debug_name（如 greet、read_dir_once）定位调用点

**章节来源**
- [fs.rs:106-177](file://rust/src/api/fs.rs#L106-L177)
- [frb_generated.rs:306-333](file://rust/src/frb_generated.rs#L306-L333)

## 结论
本项目通过 flutter_rust_bridge 实现了稳定的 FFI 桥接，API 设计遵循同步优先、错误统一、类型安全的原则。fs.rs 与 simple.rs 提供了典型示例，展示了懒加载、错误处理与初始化流程。未来可基于 tokio 引入异步 API，进一步提升性能与可扩展性。

[本节为总结，无需具体文件引用]

## 附录
- 快速开始
  - 安装依赖、重新生成绑定、运行测试与构建
- 参考命令
  - flutter pub get
  - flutter_rust_bridge_codegen generate
  - cargo test --all-targets
  - flutter build linux --debug

**章节来源**
- [README.md:229-250](file://README.md#L229-L250)