// Workbench 主壳：菜单 / 工具栏 + （左条 | 主区 | 右条）+ 状态栏。
//
// 布局对齐 IDEA New UI：左/右工具窗口条贯通内容区（工具栏下、状态栏上），面包屑并入
// 编辑器区顶部。折叠状态（showProjectView / showTerminal）保留 StatefulWidget，因为它们
// 是纯 UI 状态、不涉及服务。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_area.dart';
import 'package:freeidea/project/project_view.dart';

import 'breadcrumb.dart';
import 'menu_bar.dart';
import 'split_layout.dart';
import 'status_bar.dart';
import 'tool_window_stripe.dart';
import 'toolbar.dart';

class IdeaShell extends StatefulWidget {
  const IdeaShell({super.key});

  @override
  State<IdeaShell> createState() => _IdeaShellState();
}

class _IdeaShellState extends State<IdeaShell> {
  bool _showProjectView = true;
  bool _showTerminal = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.ide.background,
      body: Column(
        children: [
          const TopMenuBar(),
          const Toolbar(),
          Expanded(
            child: Row(
              children: [
                LeftStripe(
                  projectSelected: _showProjectView,
                  onProjectTap: () =>
                      setState(() => _showProjectView = !_showProjectView),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Breadcrumb(),
                      Expanded(child: _buildMainArea()),
                      if (_showTerminal) _buildTerminalPanel(),
                    ],
                  ),
                ),
                const RightStripe(),
              ],
            ),
          ),
          const StatusBar(),
        ],
      ),
    );
  }

  Widget _buildMainArea() {
    if (!_showProjectView) return const EditorArea();
    return ResizableSplitRow(
      left: const ProjectView(),
      right: const EditorArea(),
    );
  }

  Widget _buildTerminalPanel() {
    final ide = context.ide;
    return SizedBox(
      height: 150,
      child: Column(
        children: [
          Container(
            height: IdeSpacing.toolWindowHeaderHeight,
            decoration: BoxDecoration(
              color: ide.header,
              border: Border(
                top: BorderSide(color: ide.borderSubtle),
                bottom: BorderSide(color: ide.borderSubtle),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                _TerminalTab(label: 'Terminal', selected: true),
                _TerminalTab(label: 'Local'),
                const Spacer(),
                InkWell(
                  onTap: () => setState(() => _showTerminal = false),
                  child: Icon(Icons.close, size: 15, color: ide.textMuted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: ide.background,
              padding: const EdgeInsets.all(8),
              child: DefaultTextStyle(
                style: TextStyle(
                  fontFamily: IdeFonts.editor,
                  fontSize: 12,
                  color: ide.textSecondary,
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('\$ cargo run'),
                    Text('Compiling freeidea v0.1.0...'),
                    Text('Finished dev [unoptimized + debuginfo] target(s)'),
                    SizedBox(height: 4),
                    Text(
                      '(Placeholder. Real PTY arrives in M3.)',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 工具窗口底部的 tab 式切换按钮（New UI：小写、选中带强调色下划线）。
class _TerminalTab extends StatelessWidget {
  final String label;
  final bool selected;

  const _TerminalTab({required this.label, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: selected ? ide.textPrimary : ide.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            height: 2,
            color: selected ? ide.accent : Colors.transparent,
          ),
        ],
      ),
    );
  }
}
