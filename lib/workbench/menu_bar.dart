// 顶部菜单栏（IDEA 风格的 File / Edit / View / ... 条）。
//
// 命名取 TopMenuBar 而非 MenuBar，避免与 Flutter Material 自带的 MenuBar 类名冲突。
//
// M1 保留纯文本占位（无下拉），保持与旧 main.dart 视觉一致；
// M2 会把每一项替换为 PopupMenuButton + [ActionRegistry] 派发的 Action。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';

class TopMenuBar extends StatelessWidget implements PreferredSizeWidget {
  const TopMenuBar({super.key});

  static const _menus = <String>[
    'File',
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
  Widget build(BuildContext context) {
    return Container(
      color: IdeColors.panel,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          for (final m in _menus)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Text(
                  m,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
