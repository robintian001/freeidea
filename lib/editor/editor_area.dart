// 中央编辑器区域。
//
// M1 结构：上方占位 TabBar + 下方内容区。内容区根据 selectedFileProvider：
// - 未选中：显示 "No file open" 提示
// - 已选中：显示静态 CodeEditorWidget，内容用 "// <basename>\n// (M2 will load)" 占位
//   注意 M1 明确不做实际文件读取（不 load 真实内容），M2 起接入 BufferHandle。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/project/file_node.dart';

import 'code_editor.dart';

class EditorArea extends ConsumerWidget {
  const EditorArea({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedFileProvider);
    return Container(
      color: IdeColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TabBar(selectedPath: selected),
          Expanded(
            child: selected == null
                ? const _EmptyHint()
                : CodeEditorWidget(
                    key: ValueKey(selected),
                    initialCode: _placeholderFor(selected),
                    language: _langOf(selected),
                  ),
          ),
        ],
      ),
    );
  }

  static String _placeholderFor(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    return '// $name\n'
        '// (M2 will load real content via BufferHandle)\n'
        '// Currently shown as placeholder only.\n';
  }

  static String _langOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.dart')) return 'dart';
    if (lower.endsWith('.rs')) return 'rust';
    if (lower.endsWith('.py')) return 'python';
    if (lower.endsWith('.md')) return 'markdown';
    if (lower.endsWith('.json')) return 'json';
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) return 'yaml';
    if (lower.endsWith('.toml')) return 'toml';
    return 'plaintext';
  }
}

class _TabBar extends StatelessWidget {
  final String? selectedPath;
  const _TabBar({required this.selectedPath});

  @override
  Widget build(BuildContext context) {
    final name = selectedPath?.split(RegExp(r'[/\\]')).last;
    return Container(
      height: 32,
      color: IdeColors.header,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: name == null
          ? const Text(
              'No editor tab',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            )
          : Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  color: IdeColors.background,
                  child: Text(
                    name,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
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
            'Select a file from the Project view to preview it here.',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
          SizedBox(height: 4),
          Text(
            '(Real file loading arrives in M2 with BufferHandle.)',
            style: TextStyle(color: Colors.white24, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
