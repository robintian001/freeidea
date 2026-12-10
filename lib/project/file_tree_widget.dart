// 递归文件树渲染。
//
// 结构：
// - [FileTreeWidget] 顶层入口，绑定项目根
// - [_DirNode] 一个目录：watch fileTreeProvider(path) 拉子项；watch dirExpandedProvider(path) 决定是否渲染子
// - [_FileNodeRow] 一个文件：点击写入 selectedFileProvider
//
// 每层缩进 [indentPerLevel] 像素。顶层包 SingleChildScrollView 以免大目录溢出；
// 仍未做真正的虚拟化，超长列表留给 M4 换 SliverList + 平坦化模型。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/services/project_service.dart';

import 'file_node.dart';
import 'file_tree_actions.dart';

/// 按扩展名给文件挑一个近似 JetBrains 文件类型的图标（Tab / 树共用）。
IconData fileIconFor(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.dart')) return Icons.flutter_dash;
  if (lower.endsWith('.rs')) return Icons.settings_outlined;
  if (lower.endsWith('.md')) return Icons.description_outlined;
  if (lower.endsWith('.toml') ||
      lower.endsWith('.yaml') ||
      lower.endsWith('.yml')) {
    return Icons.settings_suggest_outlined;
  }
  if (lower.endsWith('.json')) return Icons.data_object_outlined;
  if (lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.svg')) {
    return Icons.image_outlined;
  }
  return Icons.insert_drive_file_outlined;
}

class FileTreeWidget extends ConsumerWidget {
  /// 根路径；默认取 [projectRootProvider]。
  final String? rootOverride;
  final double indentPerLevel;

  const FileTreeWidget({
    super.key,
    this.rootOverride,
    this.indentPerLevel = IdeSpacing.treeIndent,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String root = rootOverride ?? ref.watch(projectRootProvider);
    // 顶层直接把根当成一个已展开目录渲染，避免显示 "freeidea" 头一层。
    // 包一层纵向滚动，防止大目录/深层展开时 Column 超出固定高度溢出。
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: _DirChildren(
        path: root,
        depth: 0,
        indentPerLevel: indentPerLevel,
      ),
    );
  }
}

class _DirChildren extends ConsumerWidget {
  final String path;
  final int depth;
  final double indentPerLevel;

  const _DirChildren({
    required this.path,
    required this.depth,
    required this.indentPerLevel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncNodes = ref.watch(fileTreeProvider(path));
    final ide = context.ide;
    return asyncNodes.when(
      loading: () => Padding(
        padding: EdgeInsets.only(left: 26 + depth * indentPerLevel, top: 8),
        child: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (e, _) => Padding(
        padding: EdgeInsets.only(left: 26 + depth * indentPerLevel, top: 4),
        child: Text('$e', style: const TextStyle(color: Colors.redAccent)),
      ),
      data: (nodes) {
        if (nodes.isEmpty) {
          return GestureDetector(
            onSecondaryTapDown: (d) => showFileTreeContextMenu(
              context: context,
              ref: ref,
              dirPath: path,
              position: d.globalPosition,
            ),
            child: Padding(
              padding:
                  EdgeInsets.only(left: 26 + depth * indentPerLevel, top: 4),
              child: Text(
                '(empty)',
                style: TextStyle(
                  color: ide.textFaint,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final node in nodes)
              node.isDir
                  ? _DirNode(
                      node: node,
                      depth: depth,
                      indentPerLevel: indentPerLevel,
                    )
                  : _FileNodeRow(
                      node: node,
                      depth: depth,
                      indentPerLevel: indentPerLevel,
                    ),
          ],
        );
      },
    );
  }
}

class _DirNode extends ConsumerWidget {
  final FileNode node;
  final int depth;
  final double indentPerLevel;

  const _DirNode({
    required this.node,
    required this.depth,
    required this.indentPerLevel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expanded = ref.watch(dirExpandedProvider(node.path));
    final toggle = ref.read(dirExpandedProvider(node.path).notifier);
    final ide = context.ide;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onSecondaryTapDown: (d) => showFileTreeContextMenu(
            context: context,
            ref: ref,
            node: node,
            position: d.globalPosition,
          ),
          child: InkWell(
            onTap: () => toggle.state = !expanded,
            child: SizedBox(
              height: IdeSpacing.treeRowHeight,
              child: Row(
                children: [
                  SizedBox(width: 4 + depth * indentPerLevel),
                  AnimatedRotation(
                    turns: expanded ? 0.25 : 0.0,
                    duration: const Duration(milliseconds: 120),
                    child: Icon(Icons.chevron_right,
                        size: 16, color: ide.textMuted),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    expanded ? Icons.folder_open : Icons.folder,
                    size: 16,
                    color: ide.folder,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    node.name,
                    style:
                        TextStyle(color: ide.textPrimary, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded)
          _DirChildren(
            path: node.path,
            depth: depth + 1,
            indentPerLevel: indentPerLevel,
          ),
      ],
    );
  }
}

class _FileNodeRow extends ConsumerWidget {
  final FileNode node;
  final int depth;
  final double indentPerLevel;

  const _FileNodeRow({
    required this.node,
    required this.depth,
    required this.indentPerLevel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedFileProvider) == node.path;
    final ide = context.ide;
    return GestureDetector(
      onSecondaryTapDown: (d) => showFileTreeContextMenu(
        context: context,
        ref: ref,
        node: node,
        position: d.globalPosition,
      ),
      child: InkWell(
        // 点击文件：开一个编辑器 Tab（notifier 内部同步 selectedFile，驱动高亮/面包屑）。
        onTap: () => ref.read(editorTabsProvider.notifier).openFile(node.path),
        child: Container(
          height: IdeSpacing.treeRowHeight,
          color: selected ? ide.selection : null,
          child: Row(
            children: [
              SizedBox(width: 4 + depth * indentPerLevel),
              const SizedBox(width: 16), // 占位对齐 chevron
              const SizedBox(width: 2),
              Icon(
                fileIconFor(node.name),
                size: 15,
                color: selected ? ide.textOnSelection : ide.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                node.name,
                style: TextStyle(
                  color: selected ? ide.textOnSelection : ide.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
