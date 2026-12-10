// 顶部工具栏：Run / Debug / Rerun / Commit 图标按钮。
//
// M1 保留按钮 + tooltip 但不接动作；M7 会接入 [RunConfig]，M6 会接入 [Vcs]。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';

class Toolbar extends StatelessWidget {
  const Toolbar({super.key});

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Container(
      height: IdeSpacing.toolbarHeight,
      color: ide.header,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          _Button(icon: Icons.play_arrow, tooltip: 'Run'),
          _Button(icon: Icons.bug_report_outlined, tooltip: 'Debug'),
          VerticalDivider(width: 12, thickness: 1, color: ide.border),
          _Button(icon: Icons.replay, tooltip: 'Rerun'),
          const Spacer(),
          _Button(icon: Icons.commit, tooltip: 'Commit'),
        ],
      ),
    );
  }
}

class _Button extends StatelessWidget {
  final IconData icon;
  final String tooltip;

  const _Button({
    required this.icon,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 18, color: context.ide.textSecondary),
      tooltip: tooltip,
      // M1 暂不接真实动作；M6/M7 接入 Vcs / RunConfig 后替换为 ActionRegistry 派发。
      onPressed: () {},
      padding: const EdgeInsets.symmetric(horizontal: 4),
      constraints: const BoxConstraints(),
    );
  }
}
