// 顶部菜单栏（IDEA 风格的 File / Edit / View / ... 条）。
//
// 命名取 TopMenuBar 而非 MenuBar，避免与 Flutter Material 自带的 MenuBar 类名冲突。
//
// M2：File 菜单已接 editorTabsProvider（Save / Save All / Close Editor），其余
// 菜单暂保留纯文本占位；待引入 [ActionRegistry] 后统一替换为可派发动作的下拉。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';

class TopMenuBar extends ConsumerWidget implements PreferredSizeWidget {
  const TopMenuBar({super.key});

  static const _placeholderMenus = <String>[
    'Edit',
    'View',
    'Navigate',
    'Code',
    'Refactor',
    'Build',
    'Run',
    'Tools',
    'VCS',
    'Window',
    'Help',
  ];

  @override
  Size get preferredSize => const Size.fromHeight(30);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: IdeColors.panel,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const _FileMenu(),
          for (final m in _placeholderMenus) _MenuLabel(m),
        ],
      ),
    );
  }
}

/// File 下拉：Save / Save All / Close Editor，按当前 Tab 状态启用/禁用。
class _FileMenu extends ConsumerWidget {
  const _FileMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'File',
      offset: const Offset(0, 28),
      color: IdeColors.panel,
      onSelected: (value) {
        final notifier = ref.read(editorTabsProvider.notifier);
        switch (value) {
          case 'save':
            notifier.saveActive();
          case 'saveAll':
            notifier.saveAll();
          case 'close':
            notifier.closeActive();
        }
      },
      itemBuilder: (context) {
        // 弹出时读取实时状态决定各项可用性。
        final state = ref.read(editorTabsProvider);
        final active = state.active;
        final hasDirty = state.tabs.any((t) => t.dirty);
        return [
          PopupMenuItem<String>(
            value: 'save',
            enabled: active != null && active.dirty,
            child: const _MenuRow('Save', 'Ctrl+S'),
          ),
          PopupMenuItem<String>(
            value: 'saveAll',
            enabled: hasDirty,
            child: const _MenuRow('Save All', ''),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'close',
            enabled: active != null,
            child: const _MenuRow('Close Editor', 'Ctrl+W'),
          ),
        ];
      },
      child: const _MenuLabel('File'),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  final String text;
  const _MenuLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Text(
          text,
          style: const TextStyle(fontSize: 13, color: Colors.white70),
        ),
      ),
    );
  }
}

/// 菜单项：左侧标题、右侧快捷键提示（可空）。
class _MenuRow extends StatelessWidget {
  final String title;
  final String shortcut;
  const _MenuRow(this.title, this.shortcut);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title),
        if (shortcut.isNotEmpty)
          Text(
            shortcut,
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
      ],
    );
  }
}
