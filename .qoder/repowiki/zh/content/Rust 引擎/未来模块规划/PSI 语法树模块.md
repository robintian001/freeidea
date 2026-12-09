# PSI 语法树模块

<cite>
**本文档引用的文件**
- [lib.rs](file://rust/src/lib.rs)
- [mod.rs（psi）](file://rust/src/psi/mod.rs)
- [mod.rs（lang）](file://rust/src/lang/mod.rs)
- [Cargo.toml](file://rust/Cargo.toml)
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
本章节面向 PSI（程序结构接口）语法树模块，目标是说明其设计目标、整体架构与演进路线。PSI 模块在 M4 阶段作为“种子”存在，计划承载 tree-sitter 解析器封装、增量重解析与节点区间缓存，并为语法高亮 layer 与后续跨文件重构提供基础能力。当前仓库中该模块以文档化占位形式呈现，为后续实现预留扩展点。

## 项目结构
Rust 侧采用单一 crate 组织，FFI 边界仅暴露 api 模块；psi 与 lang 等模块通过 pub(crate) 暴露给内部使用。PSI 模块位于 rust/src/psi，语言注册与 grammar 加载位于 rust/src/lang。

```mermaid
graph TB
A["lib.rs<br/>crate 入口"] --> B["api/<br/>FFI 边界"]
A --> C["buffer/<br/>文本缓冲"]
A --> D["psi/<br/>PSI 语法树M4 种子"]
A --> E["lang/<br/>语言注册与 grammarM4 种子"]
A --> F["index/<br/>符号索引M5"]
A --> G["vcs/<br/>版本控制M6"]
A --> H["terminal/<br/>终端M3"]
A --> I["run/<br/>运行配置M7"]
A --> J["plugin/<br/>插件M8"]
```

图表来源
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)

章节来源
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [README.md:94-133](file://README.md#L94-L133)

## 核心组件
- PSI 模块：负责 tree-sitter AST 的封装、增量重解析与节点区间缓存，服务于语法高亮层与未来跨文件重构。
- 语言模块：负责语言注册、grammar 加载、LSP server 描述以及注释/字符串词法信息，为 PSI 提供多语言支持。
- 构建与依赖：通过 Cargo.toml 声明 flutter_rust_bridge、tokio、thiserror 等依赖，确保 FFI 与异步运行时可用。

章节来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)

## 架构总览
PSI 处于编辑器内核的关键位置：向上承接 buffer 层的文本变更事件，向下驱动 tree-sitter 解析与 AST 更新，并向语法高亮层与后续重构工具暴露稳定的 API。

```mermaid
graph TB
subgraph "编辑层"
BUF["buffer/<br/>文本缓冲ropey"]
end
subgraph "语言与 PSI"
LANG["lang/<br/>语言注册 / grammar 加载"]
PSI["psi/<br/>tree-sitter 封装 / 增量重解析 / 节点区间缓存"]
end
subgraph "上层消费方"
HL["语法高亮 layer"]
REFACTOR["跨文件重构规划"]
end
BUF --> PSI
LANG --> PSI
PSI --> HL
PSI --> REFACTOR
```

图表来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)

## 详细组件分析

### PSI 模块（Program Structure Interface）
- 设计目标
  - 封装 Rust tree-sitter crate，屏蔽底层解析细节。
  - 提供增量重解析与节点区间缓存，降低频繁编辑时的解析成本。
  - 为语法高亮 layer 与后续跨文件重构提供稳定 API。
- 关键职责
  - 维护每文件的 PSI 视图（AST + 区间缓存）。
  - 接收 buffer 变更并触发增量重解析。
  - 对外暴露节点遍历、符号提取、范围查询等能力。
- 数据结构与复杂度（规划）
  - 节点区间缓存：按字节偏移或行号索引，O(1)/O(log n) 查找取决于索引策略。
  - 增量重解析：基于 tree-sitter 的 change 接口，仅重解析受影响子树。
- 错误处理（规划）
  - 解析失败时回退到旧 AST 或降级为纯文本模式。
  - 统一错误类型并通过 thiserror 表达上下文。
- 内存管理（规划）
  - 使用 ropey 文本模型减少拷贝；PSI 节点引用采用轻量句柄避免深拷贝。
- 线程安全（规划）
  - 通过 tokio 任务隔离解析工作；PSI 视图读写加锁或使用不可变快照。

```mermaid
flowchart TD
Start(["编辑变更进入"]) --> Detect["检测变更区间"]
Detect --> CacheCheck{"区间命中缓存?"}
CacheCheck --> |是| Reuse["复用旧节点"]
CacheCheck --> |否| Parse["调用 tree-sitter 增量解析"]
Reuse --> Merge["合并新旧 AST"]
Parse --> Merge
Merge --> UpdateCache["更新区间缓存"]
UpdateCache --> Notify["通知高亮层/消费者"]
Notify --> End(["完成"])
```

图表来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)

章节来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)

### 语言模块（Language Registry & Grammar Loader）
- 设计目标
  - 将扩展名/内容探测映射到 language id。
  - 为每种语言提供 tree-sitter grammar、LSP server 描述、注释/字符串词法。
- 关键职责
  - 语言注册表：维护扩展名→language id 的映射。
  - Grammar 加载：按需加载对应语言的 tree-sitter grammar。
  - LSP 描述：为后续 LSP 集成提供元数据。
- 与 PSI 的关系
  - PSI 根据 language id 选择对应的 grammar 进行解析。
  - 语言模块提供注释/字符串词法，辅助 PSI 生成语义更丰富的节点。

```mermaid
classDiagram
class LanguageRegistry {
+register(ext, languageId)
+resolve(fileExt) languageId?
+list() languageId[]
}
class GrammarLoader {
+load(languageId) Parser
+isSupported(languageId) bool
}
class LspDescriptor {
+serverName string
+command string[]
+capabilities object
}
LanguageRegistry --> GrammarLoader : "按需加载"
LanguageRegistry --> LspDescriptor : "关联描述"
```

图表来源
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)

章节来源
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)

### 与 Buffer 层和上层消费的协作
- Buffer 层：提供 ropey 文本模型与 EditOp/UndoStack，向 PSI 推送变更事件。
- 语法高亮层：订阅 PSI 的 AST 变化，实时渲染高亮。
- 跨文件重构：基于 PSI 提供的符号与范围信息进行批量替换与引用查找。

```mermaid
sequenceDiagram
participant Editor as "编辑器"
participant Buffer as "Buffer 层"
participant PSI as "PSI 模块"
participant Lang as "语言模块"
participant HL as "语法高亮层"
Editor->>Buffer : 写入文本
Buffer-->>PSI : 发送 EditOp
PSI->>Lang : 解析 languageId
Lang-->>PSI : 返回 Grammar
PSI->>PSI : 增量重解析 + 更新区间缓存
PSI-->>HL : 推送 AST 变更
HL-->>Editor : 刷新高亮
```

图表来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)

## 依赖关系分析
- 外部依赖
  - flutter_rust_bridge：用于 Dart ↔ Rust 的 FFI 桥接。
  - tokio：异步运行时，支撑并发解析与 IO。
  - thiserror：统一的错误类型定义。
- 内部依赖
  - lib.rs 通过 pub(crate) 暴露 core/buffer/psi/index/lang/vcs/terminal/run/plugin 等模块。
  - psi 与 lang 为内部模块，不直接暴露给 FFI。

```mermaid
graph LR
Cargo["Cargo.toml<br/>依赖声明"] --> FRB["flutter_rust_bridge"]
Cargo --> TOKIO["tokio"]
Cargo --> THISERROR["thiserror"]
Lib["lib.rs<br/>模块组织"] --> PSI["psi 模块"]
Lib --> LANG["lang 模块"]
Lib --> BUFFER["buffer 模块"]
```

图表来源
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)

章节来源
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)

## 性能考量
- 增量重解析：利用 tree-sitter 的 change 接口，仅对受影响的子树重新解析，显著降低 CPU 开销。
- 节点区间缓存：按字节偏移或行号建立索引，快速定位节点，避免全量扫描。
- 文本模型：结合 ropey 的 rope 结构，减少大文件编辑时的拷贝与移动成本。
- 并发解析：借助 tokio 将解析任务放入后台线程池，避免阻塞 UI 线程。
- 内存优化：PSI 节点采用轻量句柄，避免深拷贝；必要时使用不可变快照保证一致性。

[本节为通用指导，不直接分析具体文件]

## 故障排查指南
- 解析失败
  - 现象：高亮异常或符号缺失。
  - 排查：检查 language id 是否正确映射；确认 grammar 是否成功加载；查看 tree-sitter 解析日志。
- 性能退化
  - 现象：编辑卡顿。
  - 排查：确认增量重解析是否生效；检查区间缓存命中率；评估文本大小与变更频率。
- 线程问题
  - 现象：数据竞争或崩溃。
  - 排查：确保 PSI 视图读写加锁或使用不可变快照；避免跨任务共享可变状态。

[本节为通用指导，不直接分析具体文件]

## 结论
PSI 模块作为 M4 阶段的“种子”，已明确设计目标与扩展点：封装 tree-sitter、实现增量重解析与节点区间缓存、为语法高亮与跨文件重构提供基础。随着 lang 模块完善与 buffer 层协同，PSI 将成为编辑器内核的核心基础设施。

[本节为总结性内容，不直接分析具体文件]

## 附录
- 使用示例（路径指引）
  - 语法分析：参考 psi 模块的解析入口与 lang 模块的 grammar 加载逻辑。
  - 节点遍历：基于 PSI 暴露的 AST 访问方法遍历节点。
  - 符号提取：结合语言模块提供的注释/字符串词法信息提取符号。
- 相关代码片段路径
  - PSI 模块定义与职责：[mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)
  - 语言模块定义与职责：[mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)
  - crate 入口与模块组织：[lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
  - 依赖与构建配置：[Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
  - 项目结构与说明：[README.md:94-133](file://README.md#L94-L133)

章节来源
- [mod.rs（psi）:1-7](file://rust/src/psi/mod.rs#L1-L7)
- [mod.rs（lang）:1-6](file://rust/src/lang/mod.rs#L1-L6)
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [Cargo.toml:1-19](file://rust/Cargo.toml#L1-L19)
- [README.md:94-133](file://README.md#L94-L133)