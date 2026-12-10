// Workbench 主壳：菜单 / 工具栏 + （左条 | 主区 | 右条）+ 状态栏。
//
// 布局对齐 IDEA New UI：左/右工具窗口条贯通内容区（工具栏下、状态栏上），面包屑并入
// 编辑器区顶部。折叠状态（showProjectView / showTerminal）保留 StatefulWidget，因为它们
// 是纯 UI 状态、不涉及服务。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_area.dart';
import 'package:freeidea/project/project_view.dart';
import 'package:freeidea/workbench/structure_panel.dart';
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
  bool _showStructure = false;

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
                  structureSelected: _showStructure,
                  onStructureTap: () =>
                      setState(() => _showStructure = !_showStructure),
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
    final editor = const EditorArea();
    final center = _showProjectView
        ? ResizableSplitRow(left: const ProjectView(), right: editor)
        : editor;
    if (!_showStructure) return center;
    // Structure 停靠主区右侧（IDEA 允许左右停靠，这里取右侧以免与 Project 争位）。
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: center),
        Container(
          width: 220,
          decoration: BoxDecoration(
            color: context.ide.panel,
            border: Border(left: BorderSide(color: context.ide.borderSubtle)),
          ),
          child: StructurePanel(
            onClose: () => setState(() => _showStructure = false),
          ),
        ),
      ],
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
