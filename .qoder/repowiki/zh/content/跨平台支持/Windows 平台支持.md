# Windows 平台支持

<cite>
**本文引用的文件**
- [windows/CMakeLists.txt](file://windows/CMakeLists.txt)
- [windows/runner/CMakeLists.txt](file://windows/runner/CMakeLists.txt)
- [windows/runner/main.cpp](file://windows/runner/main.cpp)
- [windows/runner/flutter_window.h](file://windows/runner/flutter_window.h)
- [windows/runner/flutter_window.cpp](file://windows/runner/flutter_window.cpp)
- [windows/runner/win32_window.h](file://windows/runner/win32_window.h)
- [windows/runner/win32_window.cpp](file://windows/runner/win32_window.cpp)
- [windows/runner/utils.h](file://windows/runner/utils.h)
- [windows/runner/utils.cpp](file://windows/runner/utils.cpp)
- [windows/runner/resource.h](file://windows/runner/resource.h)
- [windows/runner/Runner.rc](file://windows/runner/Runner.rc)
- [windows/runner/runner.exe.manifest](file://windows/runner/runner.exe.manifest)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能与 DPI/主题优化](#性能与-dpi主题优化)
8. [打包与分发配置](#打包与分发配置)
9. [调试技巧](#调试技巧)
10. [常见问题与排障](#常见问题与排障)
11. [结论](#结论)

## 简介
本文面向在 Windows 平台上构建、运行和分发基于 Flutter Runner 的应用，重点说明 C++ 侧的窗口管理与消息处理、CMake 构建配置、图标与清单资源集成，以及打包分发与调试实践。文档以仓库中 windows 目录下的源码为依据，提供从高层架构到代码级细节的系统化说明，帮助开发者快速定位问题并进行优化。

## 项目结构
Windows 平台的 Runner 由顶层 CMake 工程与 runner 子工程组成：
- 顶层 CMake 负责统一编译选项、Flutter 库引入、插件生成规则、安装与资源拷贝策略。
- runner 子工程定义可执行目标、链接 Flutter 运行时、注册资源脚本与清单文件。
- main.cpp 作为入口，初始化控制台、COM、DartProject，创建 FlutterWindow 并进入消息循环。
- flutter_window.cpp/h 封装 Flutter 视图控制器生命周期与消息转发。
- win32_window.cpp/h 实现 Win32 窗口类注册、DPI 感知、主题适配、消息路由等。
- utils.cpp/h 提供控制台附加与命令行参数转换工具。
- Runner.rc 与 resource.h 管理图标与版本信息；runner.exe.manifest 声明 DPI 感知与兼容性。

```mermaid
graph TB
A["顶层 CMake<br/>windows/CMakeLists.txt"] --> B["Runner 子工程<br/>windows/runner/CMakeLists.txt"]
B --> C["main.cpp"]
C --> D["flutter_window.cpp/.h"]
D --> E["win32_window.cpp/.h"]
C --> F["utils.cpp/.h"]
B --> G["Runner.rc / resource.h"]
B --> H["runner.exe.manifest"]
B --> I["Flutter 运行时与插件"]
```

**图表来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)
- [windows/runner/CMakeLists.txt:1-41](file://windows/runner/CMakeLists.txt#L1-L41)
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)
- [windows/runner/Runner.rc:1-122](file://windows/runner/Runner.rc#L1-L122)
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)

**章节来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)
- [windows/runner/CMakeLists.txt:1-41](file://windows/runner/CMakeLists.txt#L1-L41)

## 核心组件
- 入口与进程初始化：main.cpp 负责控制台附加（便于调试）、COM 初始化、DartProject 设置、命令行参数解析、窗口创建与消息循环。
- Flutter 窗口：flutter_window.cpp 继承自 Win32Window，创建 FlutterViewController，注册插件，将 Flutter 原生窗口嵌入 Win32 窗口，并在首帧回调后显示窗口。
- Win32 窗口基类：win32_window.cpp 实现窗口类注册、DPI 感知、主题切换（深色模式）、消息路由（WM_SIZE、WM_DPICHANGED、WM_ACTIVATE 等）和资源释放。
- 工具函数：utils.cpp 提供控制台附加与 UTF-16 到 UTF-8 的参数转换。
- 资源与清单：Runner.rc 注入图标与版本信息；resource.h 定义图标 ID；runner.exe.manifest 声明 PerMonitorV2 DPI 感知与系统兼容性。

**章节来源**
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)
- [windows/runner/Runner.rc:1-122](file://windows/runner/Runner.rc#L1-L122)
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)

## 架构总览
下图展示 Windows Runner 的启动流程与关键交互：

```mermaid
sequenceDiagram
participant OS as "操作系统"
participant Main as "main.cpp"
participant Utils as "utils.cpp"
participant FW as "flutter_window.cpp"
participant W32 as "win32_window.cpp"
participant Engine as "Flutter 引擎"
OS->>Main : 启动进程
Main->>Utils : CreateAndAttachConsole()
Main->>Main : CoInitializeEx(...)
Main->>FW : new FlutterWindow(project)
FW->>W32 : Create(title, origin, size)
W32->>OS : RegisterClass + CreateWindow
W32->>W32 : UpdateTheme()
FW->>Engine : 创建 FlutterViewController
FW->>Engine : RegisterPlugins(engine)
FW->>W32 : SetChildContent(view.GetNativeWindow())
FW->>Engine : SetNextFrameCallback(Show)
Engine-->>FW : 首帧回调
FW->>W32 : Show()
loop 消息循环
OS->>Main : GetMessage/DispatchMessage
Main->>FW : MessageHandler(...)
FW->>Engine : HandleTopLevelWindowProc(...)
FW->>W32 : 转发未处理消息
end
```

**图表来源**
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)

## 详细组件分析

### 窗口创建与消息处理（Win32Window）
Win32Window 是底层窗口抽象，负责：
- 窗口类注册与单例管理（WindowClassRegistrar），加载应用图标。
- 创建窗口时按 DPI 缩放尺寸，调用 UpdateTheme 应用深色模式。
- 消息路由：WM_DESTROY 清理句柄与退出逻辑、WM_DPICHANGED 调整窗口尺寸、WM_SIZE 重排子内容、WM_ACTIVATE 设置焦点、WM_DWMCOLORIZATIONCOLORCHANGED 更新主题。
- 提供 SetChildContent 将 Flutter 视图嵌入为子窗口，GetClientArea 获取客户区矩形。

```mermaid
classDiagram
class Win32Window {
+Create(title, origin, size) bool
+Show() bool
+Destroy() void
+SetChildContent(content) void
+GetHandle() HWND
+SetQuitOnClose(quit_on_close) void
+GetClientArea() RECT
-WndProc(window, message, wparam, lparam) LRESULT
-MessageHandler(hwnd, message, wparam, lparam) LRESULT
-UpdateTheme(window) void
-window_handle_ HWND
-child_content_ HWND
-quit_on_close_ bool
}
class WindowClassRegistrar {
+GetInstance() WindowClassRegistrar*
+GetWindowClass() const wchar_t*
+UnregisterWindowClass() void
-instance_ WindowClassRegistrar*
-class_registered_ bool
}
class FlutterWindow {
+OnCreate() bool
+OnDestroy() void
+MessageHandler(hwnd, message, wparam, lparam) LRESULT
-project_ DartProject
-flutter_controller_ FlutterViewController
}
Win32Window <|-- FlutterWindow : "继承"
Win32Window ..> WindowClassRegistrar : "使用"
```

**图表来源**
- [windows/runner/win32_window.h:1-103](file://windows/runner/win32_window.h#L1-L103)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)
- [windows/runner/flutter_window.h:1-34](file://windows/runner/flutter_window.h#L1-L34)
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)

**章节来源**
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)
- [windows/runner/win32_window.h:1-103](file://windows/runner/win32_window.h#L1-L103)

### Flutter 窗口集成（FlutterWindow）
FlutterWindow 在 OnCreate 中：
- 调用父类 Win32Window::OnCreate 完成基础窗口创建。
- 根据客户区尺寸创建 FlutterViewController，确保 engine 与 view 有效。
- 注册插件，将 Flutter 原生窗口嵌入 Win32 窗口。
- 设置首帧回调以显示窗口，并强制重绘以确保首次绘制可见。
- 在 MessageHandler 中将顶层窗口消息交给 Flutter 引擎处理，特殊处理 WM_FONTCHANGE 以重载系统字体。

```mermaid
flowchart TD
Start(["OnCreate 入口"]) --> BaseCreate["调用 Win32Window::OnCreate"]
BaseCreate --> GetRect["获取客户区 RECT"]
GetRect --> CreateVC["创建 FlutterViewController"]
CreateVC --> Validate{"engine/view 有效?"}
Validate --> |否| Fail["返回失败"]
Validate --> |是| RegPlugins["RegisterPlugins(engine)"]
RegPlugins --> Embed["SetChildContent(view.GetNativeWindow())"]
Embed --> FrameCallback["SetNextFrameCallback(Show)"]
FrameCallback --> ForceRedraw["ForceRedraw()"]
ForceRedraw --> Success(["返回成功"])
```

**图表来源**
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)

**章节来源**
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)
- [windows/runner/flutter_window.h:1-34](file://windows/runner/flutter_window.h#L1-L34)

### 入口与命令行参数（main.cpp 与 utils.cpp）
- main.cpp 在 wWinMain 中：
  - 尝试附加控制台以便调试输出。
  - 初始化 COM（线程单元模型）。
  - 构造 DartProject，设置 data 目录与命令行参数。
  - 创建 FlutterWindow，设置初始位置与尺寸，关闭即退出的行为。
  - 进入标准消息循环。
- utils.cpp 提供：
  - CreateAndAttachConsole：分配控制台并重定向 stdout/stderr。
  - GetCommandLineArguments：将 UTF-16 命令行参数转换为 UTF-8 字符串向量。
  - Utf8FromUtf16：安全的宽字符到 UTF-8 转换。

```mermaid
flowchart TD
Entry(["wWinMain"]) --> Console["CreateAndAttachConsole()"]
Console --> COMInit["CoInitializeEx(...)"]
COMInit --> Project["构造 DartProject(data)"]
Project --> Args["GetCommandLineArguments()"]
Args --> CreateWin["new FlutterWindow(project)"]
CreateWin --> Loop["GetMessage/TranslateMessage/DispatchMessage"]
Loop --> Exit(["CoUninitialize() 并退出"])
```

**图表来源**
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)

**章节来源**
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)
- [windows/runner/utils.h:1-20](file://windows/runner/utils.h#L1-L20)

### 资源与清单（Runner.rc、resource.h、runner.exe.manifest）
- Runner.rc 定义应用图标资源与版本信息（文件名、版权、产品名等），引用 resource.h 中的图标 ID。
- resource.h 定义图标常量 IDI_APP_ICON。
- runner.exe.manifest 声明 DPI 感知级别为 PerMonitorV2，并包含 Windows 10/11 兼容性条目。

```mermaid
graph LR
R["Runner.rc"] --> I["resources/app_icon.ico"]
R --> V["VS_VERSION_INFO 版本信息"]
RH["resource.h"] --> RID["IDI_APP_ICON = 101"]
M["runner.exe.manifest"] --> DPI["PerMonitorV2 DPI 感知"]
M --> COMP["Windows 10/11 兼容性"]
```

**图表来源**
- [windows/runner/Runner.rc:1-122](file://windows/runner/Runner.rc#L1-L122)
- [windows/runner/resource.h:1-17](file://windows/runner/resource.h#L1-L17)
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)

**章节来源**
- [windows/runner/Runner.rc:1-122](file://windows/runner/Runner.rc#L1-L122)
- [windows/runner/resource.h:1-17](file://windows/runner/resource.h#L1-L17)
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)

## 依赖关系分析
- 顶层 CMake 启用 Unicode、统一编译特性（C++17、警告级别、异常禁用）、Profile 构建配置映射到 Release 链接与编译标志。
- runner 子工程链接 flutter 与 flutter_wrapper_app，额外链接 dwmapi.lib 用于深色模式 API。
- 通过 include(flutter/generated_plugins.cmake) 自动包含插件构建规则。
- install 阶段将可执行文件、Flutter 库、ICU 数据、插件库、native assets 与 flutter_assets 复制到安装目录，保证 Visual Studio 内直接运行。

```mermaid
graph TB
Top["顶层 CMake<br/>windows/CMakeLists.txt"] --> Sub["runner 子工程<br/>windows/runner/CMakeLists.txt"]
Sub --> FL["flutter 运行时"]
Sub --> FW["flutter_wrapper_app"]
Sub --> DWM["dwmapi.lib"]
Top --> Gen["generated_plugins.cmake"]
Top --> Inst["install 规则"]
Inst --> Bin["freeidea.exe"]
Inst --> Libs["Flutter 库/插件库"]
Inst --> Data["ICU 数据/Assets/AOT"]
```

**图表来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)
- [windows/runner/CMakeLists.txt:1-41](file://windows/runner/CMakeLists.txt#L1-L41)

**章节来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)
- [windows/runner/CMakeLists.txt:1-41](file://windows/runner/CMakeLists.txt#L1-L41)

## 性能与 DPI/主题优化
- DPI 感知：
  - manifest 声明 PerMonitorV2，确保多显示器与高 DPI 场景下正确缩放。
  - 动态加载 EnableNonClientDpiScaling（User32.dll）以在非客户端区域启用 DPI 缩放。
  - 处理 WM_DPICHANGED 消息，按新矩形调整窗口尺寸。
- 主题适配：
  - 读取注册表键值判断用户偏好（AppsUseLightTheme），调用 DwmSetWindowAttribute 启用沉浸式深色模式。
  - 监听 WM_DWMCOLORIZATIONCOLORCHANGED 以响应系统主题变化。
- 首帧渲染：
  - 在 OnCreate 中先创建 FlutterViewController 再设置 NextFrameCallback 显示窗口，避免闪烁或重复表面创建。
  - ForceRedraw 确保首帧已完成的场景下窗口仍被显示。

**章节来源**
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)
- [windows/runner/flutter_window.cpp:1-72](file://windows/runner/flutter_window.cpp#L1-L72)

## 打包与分发配置
- 安装目录布局：
  - 可执行文件与 Flutter 库、插件库位于同一目录，便于原地运行。
  - data 目录存放 ICU 数据、flutter_assets 与 AOT 库（Profile/Release）。
- 构建类型：
  - Debug/Profile/Release 三种构建类型，Profile 复用 Release 链接与编译选项。
- 插件与 native assets：
  - 通过 generated_plugins.cmake 自动包含插件构建规则。
  - 安装阶段复制 native_assets/windows 目录至安装路径。
- Visual Studio 集成：
  - 默认将 install 步骤加入默认构建，使 VS 可直接运行产物。

**章节来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)

## 调试技巧
- 控制台输出：
  - 当存在控制台或处于调试器时，CreateAndAttachConsole 会分配控制台并重定向 stdout/stderr，便于打印日志。
- 命令行参数：
  - GetCommandLineArguments 将 UTF-16 参数转为 UTF-8，方便在 Dart 层接收。
- Visual Studio 调试：
  - 使用 VS 打开解决方案，选择 Debug 配置，直接启动 freeidea.exe。
  - 在 main.cpp 与 flutter_window.cpp 设置断点，观察窗口创建与消息处理流程。
- WinDbg 调试：
  - 附加到运行中的 freeidea.exe，查看堆栈与内存状态，排查崩溃与死锁。
  - 结合 .loadby sos clr 与 !dumpheap 等命令分析托管对象（若涉及 Dart 引擎内部）。
- 常见陷阱：
  - 未初始化 COM 可能导致部分插件或系统 API 不可用。
  - 未正确处理 WM_DESTROY 会导致窗口句柄泄漏。

**章节来源**
- [windows/runner/utils.cpp:1-70](file://windows/runner/utils.cpp#L1-L70)
- [windows/runner/main.cpp:1-44](file://windows/runner/main.cpp#L1-L44)

## 常见问题与排障
- DLL 依赖缺失：
  - 确认 flutter.dll、插件库与 native assets 已随可执行文件一同安装。
  - 检查 install 规则是否将 PLUGIN_BUNDLED_LIBRARIES 与 NATIVE_ASSETS_DIR 复制到安装目录。
- 权限配置：
  - 写入 data 目录需要相应权限，建议将 data 目录置于用户可写路径。
  - 若需修改注册表读取主题偏好，当前仅读取 HKCU 键值，通常无需管理员权限。
- DPI 与主题异常：
  - 确认 manifest 中 dpiAwareness 为 PerMonitorV2。
  - 检查 WM_DPICHANGED 与 WM_DWMCOLORIZATIONCOLORCHANGED 消息是否被正确处理。
- 图标与版本信息：
  - 确保 resources/app_icon.ico 存在且 Runner.rc 正确引用。
  - 版本信息来自 FLUTTER_VERSION_* 宏，构建时需确保这些宏已定义。

**章节来源**
- [windows/CMakeLists.txt:1-109](file://windows/CMakeLists.txt#L1-L109)
- [windows/runner/Runner.rc:1-122](file://windows/runner/Runner.rc#L1-L122)
- [windows/runner/runner.exe.manifest:1-15](file://windows/runner/runner.exe.manifest#L1-L15)
- [windows/runner/win32_window.cpp:1-289](file://windows/runner/win32_window.cpp#L1-L289)

## 结论
本文系统梳理了 Windows 平台 Runner 的 C++ 实现与窗口管理，涵盖窗口创建、消息处理、DPI 与主题适配、CMake 构建与安装、资源与清单集成、打包分发与调试实践。理解这些组件的职责与交互有助于在 Windows 上高效构建、调试与发布 Flutter 应用，同时规避常见的依赖与权限问题。