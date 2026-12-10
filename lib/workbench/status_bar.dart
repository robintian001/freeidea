// 底部状态栏：左侧 Git 分支，右侧编码 / 缩进 / 语言（可点下拉）。
//
// 语言根据选中文件扩展名推断。M1 不做真实 VCS 探测，分支写死 "master*"；
// M6 接 git2 后 [BranchLabel] 换成 provider。
//
// M2.5 体验打磨：编码 / 缩进 / 语言 拆成三个可点片段，弹出 New UI 下拉。当前仅
// “交互壳”——选中项会更新可见标签，但不会真正重编码 / 重排缩进 / 切换语法高亮
// （那些副作用分别归 M4 语法、M5 LSP 等）。切文件时清空语言覆盖，回落推断值。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/project/file_node.dart';

class StatusBar extends ConsumerStatefulWidget {
  const StatusBar({super.key});

  @override
  ConsumerState<StatusBar> createState() => _StatusBarState();
}

class _StatusBarState extends ConsumerState<StatusBar> {
  static const _encodings = <String>[
    'UTF-8',
    'UTF-16',
    'ISO-8859-1',
    'windows-1252',
    'ASCII',
  ];
  static const _indents = <String>[
    '2 spaces',
    '4 spaces',
    '8 spaces',
    'Tab',
  ];
  static const _languages = <String>[
    'Plain Text',
    'Dart',
    'Rust',
    'Python',
    'JavaScript',
    'TypeScript',
    'JSON',
    'YAML',
    'TOML',
    'Markdown',
    'C',
    'C++',
  ];

  String _encoding = 'UTF-8';
  String _indent = '4 spaces';
  String? _languageOverride;
  String? _lastPath;

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedFileProvider);
    final derived = _languageOf(selected);
    // 换文件时回落语言到推断值（普通字段变更，本帧即生效，无需额外 setState）。
    if (selected != _lastPath) {
      _lastPath = selected;
      _languageOverride = null;
    }
    final language = _languageOverride ?? derived;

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
          Row(
            children: [
              _StatusChip(
                label: _encoding,
                tooltip: 'File Encoding',
                items: _encodings,
                selected: _encoding,
                onSelected: (v) => setState(() => _encoding = v),
              ),
              const _Dot(),
              _StatusChip(
                label: _indent,
                tooltip: 'Indentation',
                items: _indents,
                selected: _indent,
                onSelected: (v) => setState(() => _indent = v),
              ),
              const _Dot(),
              _StatusChip(
                label: language,
                tooltip: 'Language',
                items: _languages,
                selected: language,
                onSelected: (v) => setState(() => _languageOverride = v),
              ),
            ],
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

/// 分隔点：与 IDEA 状态栏一致的 ` · ` 视觉节奏。
class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => const Text(
        '  ·  ',
        style: TextStyle(fontSize: 11, color: IdeColors.textMuted),
      );
}

/// 可点状态片段：悬停淡色块，点击弹出 New UI 下拉选择。
class _StatusChip extends StatefulWidget {
  final String label;
  final String tooltip;
  final List<String> items;
  final String selected;
  final ValueChanged<String> onSelected;

  const _StatusChip({
    required this.label,
    required this.tooltip,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<_StatusChip> createState() => _StatusChipState();
}

class _StatusChipState extends State<_StatusChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: PopupMenuButton<String>(
        tooltip: widget.tooltip,
        // 底部栏，菜单向上展开（Flutter 会自动避让屏幕边缘）。
        offset: const Offset(0, -8),
        onSelected: widget.onSelected,
        itemBuilder: (context) => [
          for (final item in widget.items)
            PopupMenuItem<String>(
              value: item,
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: item == widget.selected
                        ? const Icon(Icons.check,
                            size: 14, color: IdeColors.accent)
                        : null,
                  ),
                  Text(item),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: _hover ? IdeColors.controls : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            widget.label,
            style: const TextStyle(
                fontSize: 11, color: IdeColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
