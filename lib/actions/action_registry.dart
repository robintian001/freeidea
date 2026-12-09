// 全局 Action 注册表（M2 起使用）。
//
// 用途：菜单项 / 工具栏按钮 / 快捷键 都通过 [id] 从这里查 [Action] 实例，
// 保证一份实现多处绑定。M1 只提供接口，具体注册在 bootstrap 里做。
import 'action.dart';

typedef ActionFactory = Action Function();

class ActionRegistry {
  final Map<String, ActionFactory> _factories = {};

  void register(String id, ActionFactory factory) {
    assert(!_factories.containsKey(id), 'duplicate action id: $id');
    _factories[id] = factory;
  }

  Action? lookup(String id) => _factories[id]?.call();

  Iterable<String> get registeredIds => _factories.keys;
}
