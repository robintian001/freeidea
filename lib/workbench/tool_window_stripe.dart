// 工具窗口条（activity bar）：IDEA New UI 左/右两侧的竖排图标栏。
//
// 左侧承载 Project / Structure / 等工具窗口的入口图标；选中的图标以强调色高亮并带
// 左侧指示条。右侧仅做占位（Commit / 问题视图等留待后续里程碑接入）。
import 'package:flutter/material.dart';

import 'package:freeidea/app/settings_dialog.dart';
import 'package:freeidea/app/theme.dart';

/// 左侧工具窗口条。当前仅 [onProjectTap] 接真实折叠逻辑，其余为占位（disabled）。
class LeftStripe extends StatelessWidget {
  final bool projectSelected;
  final VoidCallback onProjectTap;

  const LeftStripe({
    super.key,
    required this.projectSelected,
    required this.onProjectTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: IdeSpacing.stripeWidth,
      color: IdeColors.panel,
      child: Column(
        children: [
          const SizedBox(height: 4),
          _StripeIcon(
            icon: Icons.folder_open,
            tooltip: 'Project',
            selected: projectSelected,
            onTap: onProjectTap,
          ),
          const _StripeIcon(
            icon: Icons.account_tree_outlined,
            tooltip: 'Structure',
          ),
          const _StripeIcon(
            icon: Icons.bookmarks_outlined,
            tooltip: 'Bookmarks',
          ),
          const Spacer(),
          _StripeIcon(
            icon: Icons.settings_outlined,
            tooltip: 'Settings',
            onTap: () => showSettingsDialog(context),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// 右侧细条（占位，后续放 Commit / 通知等）。
class RightStripe extends StatelessWidget {
  const RightStripe({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: IdeSpacing.stripeWidth,
      color: IdeColors.panel,
      child: Column(
        children: const [
          SizedBox(height: 4),
          _StripeIcon(icon: Icons.commit_outlined, tooltip: 'Commit'),
        ],
      ),
    );
  }
}

class _StripeIcon extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback? onTap;

  const _StripeIcon({
    required this.icon,
    required this.tooltip,
    this.selected = false,
    this.onTap,
  });

  @override
  State<_StripeIcon> createState() => _StripeIconState();
}

class _StripeIconState extends State<_StripeIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final color = widget.selected
        ? IdeColors.textPrimary
        : (enabled ? IdeColors.textSecondary : IdeColors.textFaint);
    return Tooltip(
      message: widget.tooltip,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        child: Container(
          width: IdeSpacing.stripeWidth,
          height: IdeSpacing.stripeWidth,
          decoration: BoxDecoration(
            color: _hover ? IdeColors.controls : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: widget.selected ? IdeColors.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: 20,
            color: widget.selected ? IdeColors.accent : color,
          ),
        ),
      ),
    );
  }
}
