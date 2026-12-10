// 底部状态栏：左侧 Git 分支，右侧编码 / 缩进 / 语言。
//
// 语言根据选中文件扩展名推断。M1 不做真实 VCS 探测，分支写死 "master*"；
// M6 接 git2 后 [BranchLabel] 换成 provider。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/project/file_node.dart';

class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedFileProvider);
    final language = _languageOf(selected);
    final tabs = ref.watch(editorTabsProvider);
    final unsaved = tabs.tabs.where((t) => t.dirty).length;
    return Container(
      height: IdeSpacing.statusBarHeight,
      color: IdeColors.header,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.call_split,
                  size: 13, color: IdeColors.textSecondary),
              const SizedBox(width: 5),
              const Text(
                'master*',
                style: TextStyle(fontSize: 11, color: IdeColors.textSecondary),
              ),
              if (unsaved > 0) ...[
                const SizedBox(width: 12),
                const Icon(Icons.circle, size: 7, color: IdeColors.accent),
                const SizedBox(width: 4),
                Text(
                  '$unsaved unsaved',
                  style: const TextStyle(
                      fontSize: 11, color: IdeColors.textSecondary),
                ),
              ],
            ],
          ),
          Text(
            'UTF-8  ·  4 spaces  ·  $language',
            style: const TextStyle(fontSize: 11, color: IdeColors.textSecondary),
          ),
        ],
      ),
    );
  }

  static String _languageOf(String? path) {
    if (path == null) return 'Plain Text';
    final lower = path.toLowerCase();
    if (lower.endsWith('.dart')) return 'Dart';
    if (lower.endsWith('.rs')) return 'Rust';
    if (lower.endsWith('.py')) return 'Python';
    if (lower.endsWith('.md')) return 'Markdown';
    if (lower.endsWith('.json')) return 'JSON';
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) return 'YAML';
    if (lower.endsWith('.toml')) return 'TOML';
    if (lower.endsWith('.c') || lower.endsWith('.h')) return 'C';
    if (lower.endsWith('.cpp') ||
        lower.endsWith('.cc') ||
        lower.endsWith('.hpp')) {
      return 'C++';
    }
    return 'Plain Text';
  }
}
