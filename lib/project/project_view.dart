// 左侧 Project 工具窗口。
//
// 结构：Header（"Project" + 折叠按钮）+ 内容 = [FileTreeWidget]。
// 未来把 header 抽出为通用 [ToolWindow] 组件，与 Terminal/Structure 面板共享。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/workbench/tool_window.dart';

import 'file_tree_widget.dart';

class ProjectView extends ConsumerWidget {
  const ProjectView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final root = ref.watch(projectRootProvider);
    final rootName = _basename(root);
    final ide = context.ide;
    return ToolWindow(
      title: 'Project',
      subtitle: rootName,
      child: Container(
        color: ide.background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 4),
              child: Text(
                rootName,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: ide.textPrimary,
                  fontSize: 13,
                ),
              ),
            ),
            const Expanded(child: FileTreeWidget()),
          ],
        ),
      ),
    );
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
