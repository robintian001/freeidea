// 面包屑：项目根 > 相对目录 > 选中文件。
//
// 数据源：projectRootProvider + selectedFileProvider。未选中文件时只显示项目根。
// M4-4c：当末段（文件）正是当前编辑器活动文件时，把它做成可点入口——弹出该文件的
// 符号列表（find_symbols），选中即跳行（revealEditorLine），实现「面包屑可点跳转」。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/psi_service.dart';
import 'package:freeidea/project/file_node.dart';

class Breadcrumb extends ConsumerWidget {
  const Breadcrumb({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final root = ref.watch(projectRootProvider);
    final selected = ref.watch(selectedFileProvider);
    final active = ref.watch(editorTabsProvider).active;
    final segments = _computeSegments(root, selected);
    final ide = context.ide;
    // 仅当末段就是当前编辑器活动文件时，文件段才可点跳转（否则是纯路径展示）。
    final fileClickable =
        active != null && selected != null && selected == active.path;
    return Container(
      height: 30,
      color: ide.header,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < segments.length; i++) ...[
                    if (i == segments.length - 1 && fileClickable)
                      _FileCrumb(tab: active)
                    else
                      Text(
                        segments[i],
                        style: TextStyle(
                          fontSize: 12,
                          color: i == segments.length - 1
                              ? ide.textPrimary
                              : ide.textSecondary,
                        ),
                      ),
                    if (i != segments.length - 1)
                      Text(
                        '  ›  ',
                        style: TextStyle(fontSize: 12, color: ide.textFaint),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static List<String> _computeSegments(String root, String? selected) {
    final rootName = _basename(root);
    if (selected == null || !selected.startsWith(root)) {
      return [rootName];
    }
    final rel = selected.substring(root.length);
    final parts = rel
        .replaceAll(r'\', '/')
        .split('/')
        .where((p) => p.isNotEmpty)
        .toList();
    return [rootName, ...parts];
  }

  static String _basename(String path) {
    final trimmed = path.endsWith('/') || path.endsWith(r'\')
        ? path.substring(0, path.length - 1)
        : path;
    final idx = trimmed.lastIndexOf('/');
    final idx2 = trimmed.lastIndexOf(r'\');
    final cut = idx > idx2 ? idx : idx2;
    return cut >= 0 ? trimmed.substring(cut + 1) : trimmed;
  }
}

/// 可点文件面包屑段：点开时按需取符号（不在 build 里做 FFI），选中跳行。
class _FileCrumb extends ConsumerWidget {
  final EditorTab tab;
  const _FileCrumb({required this.tab});

  void _jump(WidgetRef ref, int line) {
    revealEditorLine(ref.read(activeEditorRegistryProvider), line);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ide = context.ide;
    return PopupMenuButton<int>(
      tooltip: 'Jump to symbol',
      itemBuilder: (context) {
        List<Symbol> symbols;
        try {
          symbols = ref.read(psiServiceProvider).symbols(tab.bufferId);
        } on PsiException {
          symbols = const [];
        }
        if (symbols.isEmpty) {
          return const [
            PopupMenuItem<int>(
              enabled: false,
              child: Text('No symbols'),
            ),
          ];
        }
        return [
          for (final s in symbols)
            PopupMenuItem<int>(
              value: s.line,
              child: Text(
                s.container == null ? s.name : '${s.container} › ${s.name}',
                style: TextStyle(fontSize: 12, color: ide.textPrimary),
              ),
            ),
        ];
      },
      onSelected: (line) => _jump(ref, line),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tab.name,
              style: TextStyle(fontSize: 12, color: ide.textPrimary),
            ),
            const SizedBox(width: 3),
            Icon(Icons.expand_more, size: 14, color: ide.textMuted),
          ],
        ),
      ),
    );
  }
}
