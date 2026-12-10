// 顶部菜单栏（IDEA 风格的 File / Edit / View / ... 条）。
//
// 命名取 TopMenuBar 而非 MenuBar，避免与 Flutter Material 自带的 MenuBar 类名冲突。
//
// M2：File / Edit 菜单已接 editorTabsProvider / activeEditorRegistryProvider
// （Save / Save All / Close / Undo / Redo / Find / Replace）；其余菜单暂保留纯文本占位，
// 待引入 [ActionRegistry] 后统一替换为可派发动作的下拉。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/editor/editor_tab.dart';

class TopMenuBar extends ConsumerWidget implements PreferredSizeWidget {
  const TopMenuBar({super.key});

  static const _placeholderMenus = <String>[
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
  Size get preferredSize =>
      const Size.fromHeight(IdeSpacing.menuBarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: context.ide.header,
      height: IdeSpacing.menuBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const _FileMenu(),
          const _EditMenu(),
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

/// Edit 下拉：Undo / Redo 接当前激活编辑器控制器；Find / Replace 唤起查找栏。
class _EditMenu extends ConsumerWidget {
  const _EditMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Edit',
      offset: const Offset(0, 28),
      onSelected: (value) {
        final registry = ref.read(activeEditorRegistryProvider);
        switch (value) {
          case 'undo':
            registry.controller?.undo();
          case 'redo':
            registry.controller?.redo();
          case 'find':
            registry.findController?.findMode();
          case 'replace':
            registry.findController?.replaceMode();
        }
      },
      itemBuilder: (context) {
        // 弹出时读取实时控制器状态决定可用性（与 re_editor 内置撤销共享同一历史）。
        final registry = ref.read(activeEditorRegistryProvider);
        final controller = registry.controller;
        final canFind = registry.findController != null;
        return [
          PopupMenuItem<String>(
            value: 'undo',
            enabled: controller != null && controller.canUndo,
            child: const _MenuRow('Undo', 'Ctrl+Z'),
          ),
          PopupMenuItem<String>(
            value: 'redo',
            enabled: controller != null && controller.canRedo,
            child: const _MenuRow('Redo', 'Ctrl+Shift+Z'),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'find',
            enabled: canFind,
            child: const _MenuRow('Find...', 'Ctrl+F'),
          ),
          PopupMenuItem<String>(
            value: 'replace',
            enabled: canFind,
            child: const _MenuRow('Replace...', 'Ctrl+H'),
          ),
        ];
      },
      child: const _MenuLabel('Edit'),
    );
  }
}

class _MenuLabel extends StatefulWidget {
  final String text;
  const _MenuLabel(this.text);

  @override
  State<_MenuLabel> createState() => _MenuLabelState();
}

class _MenuLabelState extends State<_MenuLabel> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    // New UI：菜单项悬停出现淡色圆角块。
    final ide = context.ide;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        height: IdeSpacing.menuBarHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _hover ? ide.controls : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          widget.text,
          style: TextStyle(fontSize: 13, color: ide.textPrimary),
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
    final ide = context.ide;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title),
        if (shortcut.isNotEmpty)
          Text(
            shortcut,
            style: TextStyle(color: ide.textMuted, fontSize: 12),
          ),
      ],
    );
  }
}
