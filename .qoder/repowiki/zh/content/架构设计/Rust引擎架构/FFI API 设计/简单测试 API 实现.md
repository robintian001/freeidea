# 简单测试 API 实现

<cite>
**本文引用的文件**   
- [simple.rs](file://rust/src/api/simple.rs)
- [mod.rs](file://rust/src/api/mod.rs)
- [lib.rs](file://rust/src/lib.rs)
- [frb_generated.rs](file://rust/src/frb_generated.rs)
- [simple.dart](file://lib/src/rust/api/simple.dart)
- [frb_generated.dart](file://lib/src/rust/frb_generated.dart)
- [simple_test.dart](file://integration_test/simple_test.dart)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能与基准](#性能与基准)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录](#附录)

## 简介
本文面向“简单测试 API”的实现与使用，聚焦 Rust 侧的 greet、init_app 等函数如何通过 flutter_rust_bridge 暴露给 Dart/Flutter，并在集成测试中验证应用启动与基础 UI。文档涵盖：
- 设计模式与调用约定（同步 FFI）
- 开发期功能验证流程
- 测试用例编写与断言方法
- 扩展测试 API 的实践建议
- 调试技巧与性能基准方法

## 项目结构
Rust 侧通过模块组织 API，Dart 侧由代码生成器自动生成桥接层，集成测试在 Flutter 端初始化 Rust 库并执行冒烟测试。

```mermaid
graph TB
subgraph "Rust"
A["src/lib.rs"] --> B["src/api/mod.rs"]
B --> C["src/api/simple.rs"]
C --> D["frb_generated.rs<br/>自动生成的 FFI 绑定"]
end
subgraph "Dart/Flutter"
E["lib/src/rust/frb_generated.dart<br/>RustLib 入口"] --> F["lib/src/rust/api/simple.dart<br/>自动生成的 Dart API"]
G["integration_test/simple_test.dart"] --> E
end
C -.->|"FFI 调用"| F
G --> |"初始化并运行 UI 冒烟"| E
```

**图表来源** 
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)
- [simple_test.dart:1-26](file://integration_test/simple_test.dart#L1-L26)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)
- [simple_test.dart:1-26](file://integration_test/simple_test.dart#L1-L26)

## 核心组件
- Rust 侧 API
  - greet：接收字符串参数，返回拼接后的问候语。用于快速验证跨语言调用链是否通畅。
  - init_app：应用初始化钩子，默认启用用户工具集，便于后续扩展。
- Dart 侧桥接
  - RustLib.init：加载原生库并初始化运行时。
  - simple.dart 中的 greet：将 Dart 调用转发到 Rust 侧。
- 集成测试
  - simple_test.dart：初始化 Rust 库后启动应用，断言关键静态文案存在，完成冒烟测试。

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)
- [simple_test.dart:1-26](file://integration_test/simple_test.dart#L1-L26)

## 架构总览
下图展示从 Dart 集成测试到 Rust 函数的完整调用链路，包括 FFI 编解码与同步调用模式。

```mermaid
sequenceDiagram
participant Test as "集成测试<br/>simple_test.dart"
participant DartAPI as "Dart 桥接<br/>frb_generated.dart / simple.dart"
participant Wire as "FFI 层<br/>frb_generated.rs"
participant Rust as "Rust API<br/>simple.rs"
Test->>DartAPI : 调用 RustLib.init()
DartAPI-->>Test : 初始化完成
Test->>DartAPI : 调用 greet(name)
DartAPI->>Wire : 序列化参数并发起同步调用
Wire->>Rust : 调用 crate : : api : : simple : : greet
Rust-->>Wire : 返回 String
Wire-->>DartAPI : 反序列化为 Dart 类型
DartAPI-->>Test : 返回结果
```

**图表来源** 
- [simple_test.dart:11-24](file://integration_test/simple_test.dart#L11-L24)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:10-12](file://lib/src/rust/api/simple.dart#L10-L12)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

## 详细组件分析

### Rust 侧 API：simple.rs
- 设计要点
  - 使用同步模式注解，简化演示与测试场景下的调用复杂度。
  - greet 作为最小可验证单元，输入输出均为 String，便于端到端断言。
  - init_app 提供统一初始化入口，当前仅启用默认用户工具集，为后续扩展预留空间。
- 复杂度与性能
  - greet 时间复杂度 O(n)，n 为输入长度；空间复杂度 O(n)。
  - 同步调用避免异步调度开销，适合轻量级冒烟测试。
- 错误处理
  - 当前未显式抛出错误；如需健壮性，可在业务逻辑前增加参数校验并返回 Result 或错误码。

```mermaid
flowchart TD
Start(["进入 greet"]) --> Validate["检查输入是否为空"]
Validate --> |为空| ReturnEmpty["返回空串或默认值"]
Validate --> |非空| Format["拼接问候语"]
Format --> ReturnResult["返回结果"]
ReturnEmpty --> End(["退出"])
ReturnResult --> End
```

**图表来源** 
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)

### Dart 侧桥接：frb_generated.dart 与 simple.dart
- RustLib.init
  - 负责加载原生库、建立运行时上下文，供后续 FFI 调用使用。
- simple.dart 的 greet
  - 将 Dart 调用转发至 RustLib.instance.api.crateApiSimpleGreet，完成跨语言调用。
- 调用约定
  - 同步调用，参数与返回值按 SSE 编码/解码进行传输。

```mermaid
classDiagram
class RustLib {
+init()
+initMock(api)
}
class SimpleDartAPI {
+greet(name)
}
RustLib <.. SimpleDartAPI : "实例化并调用底层 API"
```

**图表来源** 
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)

**章节来源**
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)

### 集成测试：simple_test.dart
- 测试目标
  - 确保 Rust 库初始化成功，应用能启动并渲染工作区外壳（菜单、工具栏、终端占位）。
- 断言策略
  - 针对不依赖 IO 结果的静态文案进行断言，避免环境差异导致的脆弱测试。
- 执行流程
  - 初始化 Flutter 集成测试绑定
  - 调用 RustLib.init 完成 Rust 侧初始化
  - 挂载 ProviderScope 与应用根组件
  - 触发一帧渲染后进行文本断言

```mermaid
sequenceDiagram
participant Runner as "测试运行器"
participant Test as "simple_test.dart"
participant App as "FreeideaApp"
participant Rust as "RustLib"
Runner->>Test : 执行 main()
Test->>Rust : RustLib.init()
Test->>App : pumpWidget(ProviderScope(child : FreeideaApp()))
Test->>Test : pump()
Test->>Test : 断言静态文案存在
```

**图表来源** 
- [simple_test.dart:11-24](file://integration_test/simple_test.dart#L11-L24)

**章节来源**
- [simple_test.dart:1-26](file://integration_test/simple_test.dart#L1-L26)

## 依赖关系分析
- Rust 模块
  - lib.rs 声明 api 模块，api/mod.rs 再导出 fs 与 simple。
- FFI 生成
  - frb_generated.rs 包含 wire 函数，将 Dart 调用映射到 Rust 函数，并进行编解码。
- Dart 生成
  - frb_generated.dart 提供 RustLib 入口；simple.dart 暴露 greet 便捷方法。

```mermaid
graph LR
L["rust/src/lib.rs"] --> M["rust/src/api/mod.rs"]
M --> S["rust/src/api/simple.rs"]
S --> W["rust/src/frb_generated.rs"]
W --> D1["lib/src/rust/frb_generated.dart"]
D1 --> D2["lib/src/rust/api/simple.dart"]
```

**图表来源** 
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)

**章节来源**
- [lib.rs:1-14](file://rust/src/lib.rs#L1-L14)
- [mod.rs:1-3](file://rust/src/api/mod.rs#L1-L3)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)

## 性能与基准
- 调用模型
  - 同步 FFI 调用减少线程切换与任务调度开销，适合短小、确定性的操作。
- 复杂度
  - greet 的时间与空间复杂度均与输入长度线性相关。
- 基准建议
  - 在 Rust 侧使用标准库基准或第三方基准框架对 greet 进行压力测试，覆盖不同输入长度分布。
  - 在 Dart 侧可通过集成测试循环调用多次，统计平均耗时与抖动，评估 FFI 开销。
  - 注意避免在热路径中进行大量字符串拼接或重复分配，必要时考虑复用缓冲区或流式处理。

[本节为通用指导，不直接分析具体文件]

## 故障排查指南
- 常见问题
  - 未调用 RustLib.init 导致 FFI 调用失败：确保在测试或应用启动早期调用初始化。
  - 平台原生库缺失或版本不一致：检查构建产物与代码生成版本匹配。
  - 同步调用阻塞主线程：对于耗时操作应改为异步模式或后台任务。
- 定位技巧
  - 查看 FFI 层的 debug_name 与 TaskInfo，确认调用路径与模式。
  - 在 Rust 侧添加日志或断点，结合 Dart 侧异常信息交叉定位。
  - 使用集成测试的最小化用例逐步缩小问题范围。

**章节来源**
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [frb_generated.dart:18-44](file://lib/src/rust/frb_generated.dart#L18-L44)
- [simple_test.dart:11-24](file://integration_test/simple_test.dart#L11-L24)

## 结论
简单测试 API 以最小成本打通 Rust 与 Flutter 的调用链路，greet 与 init_app 提供了清晰的验证点与扩展入口。通过集成测试的冒烟断言，可以在开发早期发现环境问题或构建配置问题。建议在后续迭代中：
- 将 greet 的参数校验与错误返回规范化
- 引入异步 API 以支持更复杂的场景
- 完善基准测试与覆盖率指标，提升稳定性与可维护性

[本节为总结性内容，不直接分析具体文件]

## 附录

### 如何在开发过程中使用这些 API 进行功能验证
- 步骤
  - 在集成测试或示例应用中调用 RustLib.init 完成初始化。
  - 调用 greet 传入不同名称，验证返回格式是否符合预期。
  - 在 UI 冒烟测试中，断言关键静态文案存在，确保应用壳层渲染正常。
- 断言方法
  - 使用 Flutter 测试框架的 expect 与 find 进行文本断言。
  - 针对边界条件（空输入、超长输入）补充用例，确保鲁棒性。

**章节来源**
- [simple_test.dart:11-24](file://integration_test/simple_test.dart#L11-L24)
- [simple.dart:10-12](file://lib/src/rust/api/simple.dart#L10-L12)

### 如何扩展测试 API 以支持更多测试场景
- 新增 API
  - 在 rust/src/api/simple.rs 中添加新函数，按需选择同步或异步模式。
  - 重新生成 FFI 绑定，确保 Dart 侧可用。
- 数据模型
  - 若需传递复杂结构，定义 Rust 结构体并在 FFI 层生成对应 Dart 类型。
- 错误处理
  - 引入 Result 或自定义错误类型，在 Dart 侧捕获并转换为友好提示。
- 测试覆盖
  - 为每个新 API 补充单元测试与集成测试，覆盖正常路径与异常分支。

**章节来源**
- [simple.rs:1-11](file://rust/src/api/simple.rs#L1-L11)
- [frb_generated.rs:80-143](file://rust/src/frb_generated.rs#L80-L143)
- [simple.dart:1-12](file://lib/src/rust/api/simple.dart#L1-L12)