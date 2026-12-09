// 诊断辅助（占位）。
//
// M1 只留骨架；后续承接：
// - 启动耗时打印（Rust lib load / Provider 首帧）
// - FFI 错误聚合上报
// - DevTools 面板里可查询的运行指标

/// 打一条 debug 日志，Release 构建里为 no-op。
/// 保持函数简单，避免到处直接依赖 `print`/`debugPrint`。
void logDiagnostic(String tag, String message) {
  assert(() {
    // ignore: avoid_print
    print('[$tag] $message');
    return true;
  }());
}
