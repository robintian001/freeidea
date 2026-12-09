// IDE 命令系统的最小接口（M2 起接入 Menu/Toolbar/Shortcut 派发）。
//
// 参考 IntelliJ 的 AnAction：
// - [Action.id] 是全局唯一标识（"editor.undo"、"vcs.commit"），
//   用于配置文件绑定、快捷键映射、命令面板搜索。
// - [Action.isEnabled] / [Action.isVisible] 依据当前 UI 上下文动态计算，
//   M2 会引入 ActionContext 的完整定义（编辑器焦点、选中节点等）。
import 'dart:async';

abstract class Action {
  String get id;
  String get title;
  String? get shortcutHint => null;

  FutureOr<void> call(ActionContext ctx);
}

/// 占位上下文对象；M2 会补完当前选中文件、编辑器 buffer、终端会话等字段。
class ActionContext {
  const ActionContext();
}
