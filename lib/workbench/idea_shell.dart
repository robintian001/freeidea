// Workbench 主壳：菜单 / 工具栏 + （左条 | 主区 | 右条）+ 状态栏。
//
// 布局对齐 IDEA New UI：左/右工具窗口条贯通内容区（工具栏下、状态栏上），面包屑并入
// 编辑器区顶部。折叠状态（showProjectView / showTerminal）保留 StatefulWidget，因为它们
// 是纯 UI 状态、不涉及服务。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_area.dart';
import 'package:freeidea/project/project_view.dart';
import 'package:freeidea/workbench/terminal_panel.dart';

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
                  terminalSelected: _showTerminal,
                  onTerminalTap: () =>
                      setState(() => _showTerminal = !_showTerminal),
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
    return SizedBox(
      height: 150,
      child: TerminalPanelHost(
        onCollapse: () => setState(() => _showTerminal = false),
      ),
    );
  }
}
