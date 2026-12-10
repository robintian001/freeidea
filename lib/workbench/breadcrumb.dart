// 面包屑：项目根 > 相对目录 > 选中文件。
//
// 数据源：projectRootProvider + selectedFileProvider。
// 未选中文件时只显示项目根。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/project/file_node.dart';

class Breadcrumb extends ConsumerWidget {
  const Breadcrumb({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final root = ref.watch(projectRootProvider);
    final selected = ref.watch(selectedFileProvider);
    final segments = _computeSegments(root, selected);
    return Container(
      height: 30,
      color: IdeColors.header,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < segments.length; i++) ...[
              TextSpan(
                text: segments[i],
                style: TextStyle(
                  color: i == segments.length - 1
                      ? IdeColors.textPrimary
                      : IdeColors.textSecondary,
                ),
              ),
              if (i != segments.length - 1)
                const TextSpan(
                  text: '  ›  ',
                  style: TextStyle(color: IdeColors.textFaint),
                ),
            ],
          ],
        ),
        style: const TextStyle(fontSize: 12),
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
