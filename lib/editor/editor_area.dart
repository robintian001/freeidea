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
      height: 34,
      color: IdeColors.header,
      child: state.tabs.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'No editor tab',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  for (var i = 0; i < state.tabs.length; i++)
                    _Tab(
                      tab: state.tabs[i],
                      active: i == state.activeIndex,
                      onTap: () => notifier.setActive(i),
                      onClose: () => notifier.closeAt(i),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Tab extends StatelessWidget {
  final EditorTab tab;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _Tab({
    required this.tab,
    required this.active,
    required this.onTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? IdeColors.background : Colors.transparent,
          border: Border(
            right: BorderSide(color: Colors.white10),
            top: active
                ? const BorderSide(color: IdeColors.accent, width: 2)
                : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            Text(
              tab.name,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontSize: 12,
              ),
            ),
            if (tab.dirty) ...[
              const SizedBox(width: 6),
              const Icon(Icons.circle, size: 8, color: IdeColors.accent),
            ],
            const SizedBox(width: 8),
            InkWell(
              onTap: onClose,
              child: const Icon(Icons.close, size: 13, color: Colors.white38),
            ),
          ],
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
          Icon(Icons.code, size: 48, color: Colors.white24),
          SizedBox(height: 12),
          Text(
            'Select a file from the Project view to open it in an editor.',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
