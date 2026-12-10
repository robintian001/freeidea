// 工具窗口条（activity bar）：IDEA New UI 左/右两侧的竖排图标栏。
//
// 左侧承载 Project / Structure / 等工具窗口的入口图标；选中的图标以强调色高亮并带
// 左侧指示条。右侧仅做占位（Commit / 问题视图等留待后续里程碑接入）。
import 'package:flutter/material.dart';

import 'package:freeidea/app/settings_dialog.dart';
import 'package:freeidea/app/theme.dart';

/// 左侧工具窗口条。[onProjectTap] / [onTerminalTap] 接真实折叠逻辑，其余为占位（disabled）。
class LeftStripe extends StatelessWidget {
  final bool projectSelected;
  final VoidCallback onProjectTap;
  final bool structureSelected;
  final VoidCallback? onStructureTap;
  final bool terminalSelected;
  final VoidCallback? onTerminalTap;

  const LeftStripe({
    super.key,
    required this.projectSelected,
    required this.onProjectTap,
    this.structureSelected = false,
    this.onStructureTap,
    this.terminalSelected = false,
    this.onTerminalTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: IdeSpacing.stripeWidth,
      color: context.ide.panel,
      child: Column(
        children: [
          const SizedBox(height: 4),
          _StripeIcon(
            icon: Icons.folder_open,
            tooltip: 'Project',
            selected: projectSelected,
            onTap: onProjectTap,
          ),
          _StripeIcon(
            icon: Icons.account_tree_outlined,
            tooltip: 'Structure',
            selected: structureSelected,
            onTap: onStructureTap,
          ),
          const _StripeIcon(
            icon: Icons.bookmarks_outlined,
            tooltip: 'Bookmarks',
          ),
          const Spacer(),
          if (onTerminalTap != null)
            _StripeIcon(
              icon: Icons.terminal,
              tooltip: 'Terminal',
              selected: terminalSelected,
              onTap: onTerminalTap,
            ),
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
      color: context.ide.panel,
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
    final ide = context.ide;
    final enabled = widget.onTap != null;
    final color = widget.selected
        ? ide.textPrimary
        : (enabled ? ide.textSecondary : ide.textFaint);
    return Tooltip(
      message: widget.tooltip,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        child: Container(
          width: IdeSpacing.stripeWidth,
          height: IdeSpacing.stripeWidth,
          decoration: BoxDecoration(
            color: _hover ? ide.controls : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: widget.selected ? ide.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: 20,
            color: widget.selected ? ide.accent : color,
          ),
        ),
      ),
    );
  }
}
