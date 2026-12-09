# Flutter Rust Bridge 配置

<cite>
**本文引用的文件**   
- [flutter_rust_bridge.yaml](file://flutter_rust_bridge.yaml)
- [frb_generated.rs](file://rust/src/frb_generated.rs)
- [Cargo.toml](file://rust/Cargo.toml)
- [mod.rs（api 模块）](file://rust/src/api/mod.rs)
- [fs.rs（文件系统 API）](file://rust/src/api/fs.rs)
- [simple.rs（示例 API）](file://rust/src/api/simple.rs)
</cite>

## 目录

1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能考虑](#性能考虑)
8. [故障排除指南](#故障排除指南)
9. [结论](#结论)
10. [附录：最佳实践与常见场景](#附录最佳实践与常见场景)

## 简介

本文面向使用 Flutter Rust Bridge 的开发者，围绕仓库中的 `flutter_rust_bridge.yaml` 配置文件和自动生成的 `rust/src/frb_generated.rs` 文件，系统说明配置项含义、类型映射机制、代码生成流程、自定义扩展方式以及调试排错方法。目标是帮助你在不深入底层 FFI 细节的前提下，正确配置并高效使用 Flutter 与 Rust 之间的桥接能力。

## 项目结构

本项目采用 Flutter + Rust 混合工程组织方式：

- Flutter 侧通过 `pubspec.yaml` 引入 `flutter_rust_bridge` 包，并在构建时触发代码生成。
- Rust 侧以 crate 形式暴露 API，并通过 `flutter_rust_bridge` 宏标记需要暴露给 Dart 的函数与类型。
- 根目录的 `flutter_rust_bridge.yaml` 指定 Rust 输入路径、Rust crate 根目录以及 Dart 输出目录。
- 自动生成文件位于 `rust/src/frb_generated.rs`，由 `flutter_rust_bridge` 在构建阶段生成。

```mermaid
graph TB
A["Flutter 应用"] --> B["Dart 层<br/>lib/src/rust"]
B --> C["flutter_rust_bridge 代码生成器"]
C --> D["Rust crate<br/>rust/"]
D --> E["API 模块<br/>rust/src/api"]
D --> F["自动生成文件<br/>rust/src/frb_generated.rs"]
C --> G["Dart 输出目录<br/>lib/src/rust"]
```

**图示来源**  
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)  
- [frb_generated.rs:1-48](file://rust/src/frb_generated.rs#L1-L48)  
- [mod.rs（api 模块）:1-3](file://rust/src/api/mod.rs#L1-L3)

**章节来源**  
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)  
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)  
- [mod.rs（api 模块）:1-3](file://rust/src/api/mod.rs#L1-L3)

## 核心组件

### flutter_rust_bridge.yaml 配置

当前仓库中的配置文件非常精简，仅包含三项关键配置：

| 配置键 | 值 | 作用说明 |
|---|---|---|
| `rust_input` | `crate::api` | 指定 Rust crate 中作为桥接入口的模块路径。代码生成器会扫描该模块及其子模块中标记为可暴露的函数与类型。 |
| `rust_root` | `rust/` | 指定 Rust crate 的根目录。构建工具据此定位 `Cargo.toml` 与源码树。 |
| `dart_output` | `lib/src/rust` | 指定 Dart 侧生成的代码输出目录。Flutter 侧将引用该目录下的生成文件。 |

这三项配置共同决定了“从哪里读取 Rust API”“Rust crate 在哪里”“Dart 代码生成到哪里”。

**章节来源**  
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

### frb_generated.rs 自动生成文件

`rust/src/frb_generated.rs` 是 `flutter_rust_bridge` 根据 Rust API 与配置自动生成的桥接代码。它承担以下职责：

- 声明生成版本与内容哈希，便于追踪生成产物是否过期。
- 引入序列化编解码相关类型与处理器。
- 生成每个 Rust 函数的 wire 层封装，负责参数反序列化、调用业务函数、结果序列化。
- 实现基础类型与自定义类型的 SseEncode/SseDecode，完成 Dart 与 Rust 之间的数据转换。
- 提供同步与异步分发逻辑，将 Dart 请求路由到对应 Rust 函数。
- 按目标平台生成 IO 或 Web 相关辅助模块。

```mermaid
flowchart TD
Start["Dart 调用 Rust 函数"] --> Decode["反序列化参数"]
Decode --> Dispatch["函数分发"]
Dispatch --> Call["调用 Rust 业务函数"]
Call --> Result{"返回结果"}
Result --> |成功| Encode["序列化返回值"]
Result --> |失败| Error["错误处理"]
Encode --> Return["返回 Dart"]
Error --> Return
```

**图示来源**  
- [frb_generated.rs:48-109](file://rust/src/frb_generated.rs#L48-L109)  
- [frb_generated.rs:305-333](file://rust/src/frb_generated.rs#L305-L333)  
- [frb_generated.rs:337-440](file://rust/src/frb_generated.rs#L337-L440)

**章节来源**  
- [frb_generated.rs:1-48](file://rust/src/frb_generated.rs#L1-L48)  
- [frb_generated.rs:48-109](file://rust/src/frb_generated.rs#L48-L109)  
- [frb_generated.rs:305-333](file://rust/src/frb_generated.rs#L305-L333)  
- [frb_generated.rs:337-440](file://rust/src/frb_generated.rs#L337-L440)

### Rust API 模块

Rust 侧通过 `#[frb(sync)]`、`#[frb(init)]` 等宏标记需要暴露给 Dart 的函数。当前项目暴露了文件系统相关 API 与简单示例 API：

- `api/mod.rs` 导出 `fs` 与 `simple` 两个子模块。
- `api/fs.rs` 提供目录读取、路径存在性检查、文本头部读取等能力。
- `api/simple.rs` 提供问候函数与应用初始化函数。

```mermaid
classDiagram
class ApiModule {
+导出 fs 模块
+导出 simple 模块
}
class FsApi {
+read_dir_once(path)
+file_exists(path)
+read_text_head(path, max_bytes)
}
class SimpleApi {
+greet(name)
+init_app()
}
ApiModule --> FsApi : "包含"
ApiModule --> SimpleApi : "包含"
```

**图示来源**  
- [mod.rs（api 模块）:1-3](file://rust/src/api/mod.rs#L1-L3)  
- [fs.rs（文件系统 API）:1-179](file://rust/src/api/fs.rs#L1-L179)  
- [simple.rs（示例 API）:1-11](file://rust/src/api/simple.rs#L1-L11)

**章节来源**  
- [mod.rs（api 模块）:1-3](file://rust/src/api/mod.rs#L1-L3)  
- [fs.rs（文件系统 API）:1-179](file://rust/src/api/fs.rs#L1-L179)  
- [simple.rs（示例 API）:1-11](file://rust/src/api/simple.rs#L1-L11)

## 架构总览

下图展示从 Flutter 调用 Rust 函数的完整链路：Dart 层调用生成代码，生成代码负责参数反序列化、函数分发、调用 Rust 业务函数、序列化返回值，最终返回 Dart。

```mermaid
sequenceDiagram
participant Dart as "Dart 层"
participant Generated as "frb_generated.rs"
participant Wire as "wire 函数"
participant RustApi as "Rust API"
participant Codec as "Sse 编解码"
Dart->>Generated : 调用桥接函数
Generated->>Wire : 进入 wire 封装
Wire->>Codec : 反序列化参数
Wire->>RustApi : 调用业务函数
RustApi-->>Wire : 返回结果
Wire->>Codec : 序列化结果
Codec-->>Generated : 序列化数据
Generated-->>Dart : 返回 Dart 对象
```

**图示来源**  
- [frb_generated.rs:48-109](file://rust/src/frb_generated.rs#L48-L109)  
- [frb_generated.rs:305-333](file://rust/src/frb_generated.rs#L305-L333)  
- [frb_generated.rs:337-440](file://rust/src/frb_generated.rs#L337-L440)

## 详细组件分析

### 配置项详解

#### rust_input

`rust_input` 指定 Rust crate 中作为桥接入口的模块路径。当前值为 `crate::api`，表示代码生成器会从 `crate::api` 开始扫描所有被 `frb` 宏标记的公开函数与类型。

- 优点：集中管理 API 入口，便于统一暴露。
- 注意：若新增 API 模块，需在 `api/mod.rs` 中导出，否则不会被扫描。

#### rust_root

`rust_root` 指定 Rust crate 根目录。构建工具据此查找 `Cargo.toml` 与源码树。

- 当前值为 `rust/`，与仓库目录结构一致。
- 若移动 Rust crate 位置，需同步更新该配置。

#### dart_output

`dart_output` 指定 Dart 侧生成代码的输出目录。

- 当前值为 `lib/src/rust`，Flutter 侧应引用该目录下的生成文件。
- 若修改输出目录，需确保 Dart 导入路径同步更新。

**章节来源**  
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

### 类型映射规则

`frb_generated.rs` 中实现了多种基础类型与自定义类型的 SseEncode/SseDecode，用于 Dart 与 Rust 之间的数据转换。当前可见的类型包括：

| Rust 类型 | Dart 类型 | 说明 |
|---|---|---|
| `String` | `String` | 通过字节序列进行编解码 |
| `bool` | `bool` | 单字节布尔值 |
| `u32` | `int` | 无符号 32 位整数 |
| `u64` | `int` | 无符号 64 位整数 |
| `i32` | `int` | 有符号 32 位整数 |
| `i64` | `int` | 有符号 64 位整数 |
| `Vec<u8>` | `Uint8List` | 字节数组 |
| `Vec<FileNode>` | `List<FileNode>` | 自定义结构体列表 |
| `FileNode` | `FileNode` | 自定义结构体 |

`FileNode` 结构体包含文件名、路径、是否目录、大小、修改时间等字段，用于前端懒加载文件树。

```mermaid
erDiagram
FILE_NODE {
string name
string path
boolean is_dir
uint64 size
int64 modified_ms
}
```

**图示来源**  
- [fs.rs（文件系统 API）:5-16](file://rust/src/api/fs.rs#L5-L16)  
- [frb_generated.rs:223-239](file://rust/src/frb_generated.rs#L223-L239)  
- [frb_generated.rs:371-380](file://rust/src/frb_generated.rs#L371-L380)

**章节来源**  
- [frb_generated.rs:208-303](file://rust/src/frb_generated.rs#L208-L303)  
- [frb_generated.rs:337-440](file://rust/src/frb_generated.rs#L337-L440)  
- [fs.rs（文件系统 API）:5-16](file://rust/src/api/fs.rs#L5-L16)

### 代码生成选项

当前配置未显式指定序列化编解码器，因此默认使用 SseCodec。`frb_generated.rs` 中多处注释表明当前使用 Sse 编解码器，并提供扩展点以切换其他编解码器。

- 默认流接收器编解码器：SseCodec
- 默认 Rust 不透明类型：RustOpaqueMoi
- 默认 Rust 自动不透明类型：RustAutoOpaqueMoi

这些默认值在生成文件的 boilerplate 部分声明，可通过配置或宏覆盖。

**章节来源**  
- [frb_generated.rs:36-42](file://rust/src/frb_generated.rs#L36-L42)  
- [frb_generated.rs:208-214](file://rust/src/frb_generated.rs#L208-L214)

### 自定义类型映射与复杂数据结构

对于复杂数据结构，如 `FileNode`，`flutter_rust_bridge` 会自动生成对应的编解码实现。若需自定义映射行为，可在 Rust 侧实现相应的 trait 或通过配置指定映射规则。

当前项目中 `FileNode` 的编解码由生成代码自动完成，字段顺序与类型均与 Rust 结构体定义保持一致。

**章节来源**  
- [fs.rs（文件系统 API）:5-16](file://rust/src/api/fs.rs#L5-L16)  
- [frb_generated.rs:223-239](file://rust/src/frb_generated.rs#L223-L239)  
- [frb_generated.rs:371-380](file://rust/src/frb_generated.rs#L371-L380)

## 依赖关系分析

Rust crate 依赖 `flutter_rust_bridge` 包，版本固定为 `2.13.0`。同时依赖 `tokio` 与 `thiserror`，分别用于异步运行时与错误处理。

```mermaid
graph TB
Cargo["Cargo.toml"] --> FRB["flutter_rust_bridge = 2.13.0"]
Cargo --> Tokio["tokio"]
Cargo --> ThisError["thiserror"]
FRB --> Generated["frb_generated.rs"]
Generated --> Api["api 模块"]
```

**图示来源**  
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)  
- [frb_generated.rs:1-48](file://rust/src/frb_generated.rs#L1-L48)  
- [mod.rs（api 模块）:1-3](file://rust/src/api/mod.rs#L1-L3)

**章节来源**  
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)

## 性能考虑

- **同步调用**：当前示例 API 使用 `#[frb(sync)]`，适合轻量操作。对于耗时操作，建议改用异步模式以避免阻塞 UI 线程。
- **数据大小限制**：`read_text_head` 对读取字节数设置了硬上限，防止误用导致内存压力。
- **序列化开销**：SseCodec 基于序列化，适合大多数场景；若对性能敏感，可评估其他编解码器。
- **懒加载**：`read_dir_once` 仅返回第一层子项，避免一次性递归整棵树，提升大目录浏览性能。

[本节为通用指导，不直接分析具体文件]

## 故障排除指南

### 常见问题

| 问题现象 | 可能原因 | 排查建议 |
|---|---|---|
| Dart 无法找到生成文件 | `dart_output` 配置错误或导入路径不正确 | 检查 `flutter_rust_bridge.yaml` 中的 `dart_output` 与 Dart 导入路径 |
| Rust 函数未被暴露 | 未在 `api/mod.rs` 中导出模块或未使用 `frb` 宏标记 | 确认模块导出与函数标记 |
| 类型映射失败 | 自定义类型未实现必要 trait 或字段顺序不一致 | 检查生成代码中的编解码实现与 Rust 结构体定义 |
| 构建时报错 | Rust crate 根目录配置错误 | 检查 `rust_root` 配置是否正确指向 `rust/` |

### 调试技巧

- 查看 `frb_generated.rs` 中的生成版本与内容哈希，确认生成产物是否与当前配置一致。
- 启用 Rust 日志或打印中间结果，定位参数反序列化与结果序列化问题。
- 使用最小复现用例验证类型映射与编解码行为。

**章节来源**  
- [frb_generated.rs:1-48](file://rust/src/frb_generated.rs#L1-L48)  
- [flutter_rust_bridge.yaml:1-3](file://flutter_rust_bridge.yaml#L1-L3)

## 结论

本仓库通过简洁的 `flutter_rust_bridge.yaml` 配置与自动生成的 `frb_generated.rs` 文件，实现了 Flutter 与 Rust 之间的高效桥接。理解配置项含义、类型映射规则与代码生成机制，有助于你快速扩展 API、自定义类型映射并解决常见问题。建议在新增 API 时遵循现有模块组织方式，并确保导出与标记正确，以获得稳定的生成结果。

[本节为总结性内容，不直接分析具体文件]

## 附录：最佳实践与常见场景

### 最佳实践

- **集中管理 API 入口**：将所有桥接函数放在 `api` 模块下，并通过 `mod.rs` 统一导出。
- **明确标注函数模式**：使用 `#[frb(sync)]` 或异步宏明确函数执行模式。
- **合理设置数据上限**：对可能的大数据读取操作设置上限，防止内存压力。
- **保持配置与目录结构一致**：修改 Rust crate 位置或 Dart 输出目录时，同步更新配置。

### 常见场景示例

- **新增文件系统 API**：在 `api/fs.rs` 中添加函数，使用 `#[frb(sync)]` 标记，并在 `mod.rs` 中确保模块已导出。
- **自定义结构体映射**：定义 Rust 结构体后，生成代码会自动为其实现编解码；如需自定义行为，可实现相应 trait。
- **切换编解码器**：参考生成文件中的注释，了解如何切换到其他编解码器以满足特定性能需求。

[本节为概念性指导，不直接分析具体文件]