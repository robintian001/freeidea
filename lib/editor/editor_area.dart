// 中央编辑器区域（M2 step-3：多 Tab + buffer 驱动；step-4：Ctrl/Cmd+S 保存）。
//
// 结构：上方真实 TabBar（每个已开文件一页，显示脏标记 ● 与关闭 ×），下方为当前激活
// Tab 的 [CodeEditorWidget]。用 ValueKey(path) 绑定编辑器 Widget，切 Tab 时重建并从
// Rust buffer 重新装载文本，保证内容不丢。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/project/file_tree_widget.dart' show fileIconFor;

class EditorArea extends ConsumerWidget {
  const EditorArea({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = ref.watch(editorTabsProvider);
    final active = tabs.active;
    final notifier = ref.read(editorTabsProvider.notifier);
    // Ctrl/Cmd+S 保存、Ctrl/Cmd+W 关闭当前激活 Tab。作为编辑器祖先，未被子控件
    // 消费的按键会气泡到此。
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            notifier.saveActive(),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            notifier.saveActive(),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
            notifier.closeActive(),
        const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () =>
            notifier.closeActive(),
      },
      child: Container(
        color: IdeColors.background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TabBar(state: tabs),
            Expanded(
              child: active == null
                  ? const _EmptyHint()
                  : CodeEditorWidget(
                      key: ValueKey(active.path),
                      bufferId: active.bufferId,
                      path: active.path,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabBar extends ConsumerWidget {
  final EditorTabsState state;
  const _TabBar({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorTabsProvider.notifier);
    return Container(
      height: IdeSpacing.tabBarHeight,
      decoration: const BoxDecoration(
        color: IdeColors.header,
        border: Border(bottom: BorderSide(color: IdeColors.borderSubtle)),
      ),
      child: state.tabs.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'No editor tab',
                  style: TextStyle(color: IdeColors.textMuted, fontSize: 12),
                ),
              ),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                children: [
                  for (var i = 0; i < state.tabs.length; i++)
                    _Tab(
                      tab: state.tabs[i],
                      active: i == state.activeIndex,
                      onTap: () => notifier.setActive(i),
                      onClose: () => notifier.closeAt(i),
                      onCloseOthers: () => notifier.closeOthers(i),
                      onCloseRight: () => notifier.closeRight(i),
                      onCloseAll: notifier.closeAll,
                    ),
                ],
              ),
            ),
    );
  }
}

class _Tab extends StatefulWidget {
  final EditorTab tab;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback onCloseOthers;
  final VoidCallback onCloseRight;
  final VoidCallback onCloseAll;

  const _Tab({
    required this.tab,
    required this.active,
    required this.onTap,
    required this.onClose,
    required this.onCloseOthers,
    required this.onCloseRight,
    required this.onCloseAll,
  });

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _hover = false;

  /// Tab 右键菜单（IDEA 风格）：Close / Close Other Tabs / Close Tabs to the Right / Close All Tabs。
  /// 用 showMenu 而非 PopupMenuButton，避免与主击激活 Tab 的手势冲突。
  Future<void> _showContextMenu(Offset globalPosition) async {
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
          globalPosition.dx, globalPosition.dy, globalPosition.dx + 1, globalPosition.dy + 1),
      items: const [
        PopupMenuItem<String>(value: 'close', child: Text('Close')),
        PopupMenuItem<String>(
            value: 'others', child: Text('Close Other Tabs')),
        PopupMenuItem<String>(
            value: 'right', child: Text('Close Tabs to the Right')),
        PopupMenuItem<String>(value: 'all', child: Text('Close All Tabs')),
      ],
    );
    switch (action) {
      case 'close':
        widget.onClose();
      case 'others':
        widget.onCloseOthers();
      case 'right':
        widget.onCloseRight();
      case 'all':
        widget.onCloseAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final active = widget.active;
    // New UI：活动 Tab 用编辑器底 + 顶部圆角区分（无彩色顶边）；非活动悬停淡亮。
    // 关闭 ×：悬停时总显；活动且不脏时常显；脏时未悬停显示 ● 点。
    final showClose = _hover || (active && !tab.dirty);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapDown: (d) => _showContextMenu(d.globalPosition),
        child: InkWell(
          onTap: widget.onTap,
          child: Container(
          height: IdeSpacing.tabBarHeight,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: active
                ? IdeColors.background
                : (_hover ? IdeColors.controls : Colors.transparent),
            borderRadius: active
                ? const BorderRadius.vertical(
                    top: Radius.circular(IdeSpacing.tabRadius),
                  )
                : BorderRadius.zero,
            border: Border(
              right: active
                  ? BorderSide.none
                  : const BorderSide(color: IdeColors.borderSubtle),
            ),
          ),
          child: Row(
            children: [
              Icon(
                fileIconFor(tab.name),
                size: 16,
                color: active ? IdeColors.textPrimary : IdeColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                tab.name,
                style: TextStyle(
                  color: active ? IdeColors.textPrimary : IdeColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              if (showClose)
                InkWell(
                  onTap: widget.onClose,
                  child: const Icon(Icons.close,
                      size: 14, color: IdeColors.textMuted),
                )
              else if (tab.dirty)
                const Icon(Icons.circle, size: 8, color: IdeColors.accent),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.code, size: 48, color: IdeColors.textFaint),
          SizedBox(height: 12),
          Text(
            'Select a file from the Project view to open it in an editor.',
            style: TextStyle(color: IdeColors.textMuted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
