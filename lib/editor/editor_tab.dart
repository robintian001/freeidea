// 编辑器多 Tab 状态模型（M2 step-3）。
//
// 一个 Tab = 一个已打开文件 ↔ Rust 侧 BufferId。文本真源在 Rust buffer，这里只存
// 元信息（路径 / 句柄 / 脏标记）。打开/关闭直接驱动 editorServiceProvider 的 FFI。
//
// 与 selectedFileProvider 联动：激活某 Tab 时同步写入选中文件，让面包屑/状态栏
// 反映当前编辑器，而文件树点击也能高亮。
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/project/file_node.dart' show selectedFileProvider;
import 'package:freeidea/services/editor_service.dart';
import 'package:freeidea/services/fs_service.dart';

/// 单个编辑器 Tab 的元信息。
class EditorTab {
  final String path;
  final int bufferId;
  final bool dirty;

  const EditorTab({
    required this.path,
    required this.bufferId,
    this.dirty = false,
  });

  String get name {
    final idx = path.lastIndexOf(RegExp(r'[/\\]'));
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  EditorTab copyWith({bool? dirty}) => EditorTab(
        path: path,
        bufferId: bufferId,
        dirty: dirty ?? this.dirty,
      );
}

/// Tab 集合 + 当前激活索引（-1 表示无）。
class EditorTabsState {
  final List<EditorTab> tabs;
  final int activeIndex;

  const EditorTabsState({this.tabs = const [], this.activeIndex = -1});

  EditorTab? get active =>
      (activeIndex >= 0 && activeIndex < tabs.length) ? tabs[activeIndex] : null;

  bool get isEmpty => tabs.isEmpty;
}

class EditorTabsNotifier extends Notifier<EditorTabsState> {
  @override
  EditorTabsState build() => const EditorTabsState();

  /// 打开文件：已开则激活，否则开缓冲并追加为新 Tab。
  void openFile(String path) {
    final existing = state.tabs.indexWhere((t) => t.path == path);
    if (existing >= 0) {
      setActive(existing);
      return;
    }
    final id = ref.read(editorServiceProvider).open(path);
    final tabs = [...state.tabs, EditorTab(path: path, bufferId: id)];
    state = EditorTabsState(tabs: tabs, activeIndex: tabs.length - 1);
    ref.read(selectedFileProvider.notifier).state = path;
  }

  void setActive(int index) {
    if (index < 0 || index >= state.tabs.length) return;
    if (index == state.activeIndex) return;
    state = state.copyWith(activeIndex: index);
    ref.read(selectedFileProvider.notifier).state = state.tabs[index].path;
  }

  void closeAt(int index) {
    if (index < 0 || index >= state.tabs.length) return;
    ref.read(editorServiceProvider).close(state.tabs[index].bufferId);
    final tabs = [...state.tabs]..removeAt(index);
    int active = state.activeIndex;
    if (tabs.isEmpty) {
      active = -1;
    } else if (index < active) {
      active -= 1;
    } else if (index == active) {
      active = active >= tabs.length ? tabs.length - 1 : active;
    }
    state = EditorTabsState(tabs: tabs, activeIndex: active);
    ref.read(selectedFileProvider.notifier).state =
        (active >= 0 && active < tabs.length) ? tabs[active].path : null;
  }

  /// 编辑回写后更新脏标记（值相同则跳过，减少重建）。
  void markDirty(String path, bool dirty) {
    final i = state.tabs.indexWhere((t) => t.path == path);
    if (i < 0 || state.tabs[i].dirty == dirty) return;
    final tabs = [...state.tabs];
    tabs[i] = tabs[i].copyWith(dirty: dirty);
    state = state.copyWith(tabs: tabs);
  }

  /// 保存指定路径：回写整份缓冲文本到磁盘 → 清缓冲脏位 → 清 Tab 脏标记。
  ///
  /// 非脏则跳过（不产生无谓写盘），返回是否实际写入。
  bool saveFile(String path) {
    final i = state.tabs.indexWhere((t) => t.path == path);
    if (i < 0) return false;
    final tab = state.tabs[i];
    if (!tab.dirty) return false;
    final svc = ref.read(editorServiceProvider);
    final text = svc.getText(tab.bufferId);
    ref.read(fsServiceProvider).write(path, text);
    svc.markSaved(tab.bufferId);
    markDirty(path, false);
    return true;
  }

  /// 保存当前激活 Tab（Ctrl+S 入口）；无激活 Tab 时为 no-op。
  bool saveActive() {
    final tab = state.active;
    if (tab == null) return false;
    return saveFile(tab.path);
  }

  /// 保存所有脏 Tab（File → Save All）；返回实际写入个数。
  int saveAll() {
    // 快照脏路径，避免 saveFile 内部 markDirty 在迭代过程中改动 state。
    final dirtyPaths =
        state.tabs.where((t) => t.dirty).map((t) => t.path).toList();
    var n = 0;
    for (final p in dirtyPaths) {
      if (saveFile(p)) n++;
    }
    return n;
  }

  /// 关闭当前激活 Tab（File → Close Editor / Ctrl+W）。
  void closeActive() {
    if (state.activeIndex < 0) return;
    closeAt(state.activeIndex);
  }

  /// 关闭除 [index] 外的所有 Tab（Tab 右键 → Close Other Tabs）。
  /// 先激活目标，再降序删除其余，保证待删索引不因删除而错位。
  void closeOthers(int index) {
    if (index < 0 || index >= state.tabs.length) return;
    setActive(index);
    for (var i = state.tabs.length - 1; i >= 0; i--) {
      if (i != index) closeAt(i);
    }
  }

  /// 关闭 [index] 右侧的所有 Tab（Tab 右键 → Close Tabs to the Right）。
  void closeRight(int index) {
    if (index < 0 || index >= state.tabs.length) return;
    for (var i = state.tabs.length - 1; i > index; i--) {
      closeAt(i);
    }
  }

  /// 关闭所有 Tab（Tab 右键 → Close All Tabs）。
  void closeAll() {
    for (var i = state.tabs.length - 1; i >= 0; i--) {
      closeAt(i);
    }
  }
}

extension on EditorTabsState {
  EditorTabsState copyWith({int? activeIndex, List<EditorTab>? tabs}) =>
      EditorTabsState(
        tabs: tabs ?? this.tabs,
        activeIndex: activeIndex ?? this.activeIndex,
      );
}

final editorTabsProvider =
    NotifierProvider<EditorTabsNotifier, EditorTabsState>(
        EditorTabsNotifier.new);
