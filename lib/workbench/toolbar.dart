// 顶部工具栏：Run / Debug / Rerun / Commit 图标按钮。
//
// M1 保留按钮 + tooltip 但不接动作；M7 会接入 [RunConfig]，M6 会接入 [Vcs]。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';

class Toolbar extends StatelessWidget {
  const Toolbar({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      color: IdeColors.panel,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          _Button(icon: Icons.play_arrow, tooltip: 'Run'),
          _Button(icon: Icons.bug_report, tooltip: 'Debug'),
          const VerticalDivider(width: 1, thickness: 1),
          _Button(icon: Icons.refresh, tooltip: 'Rerun'),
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
      icon: Icon(icon, size: 18, color: Colors.white70),
      tooltip: tooltip,
      // M1 暂不接真实动作；M6/M7 接入 Vcs / RunConfig 后替换为 ActionRegistry 派发。
      onPressed: () {},
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
    );
  }
}
