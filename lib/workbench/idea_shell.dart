// Workbench 主壳：把菜单 / 工具栏 / 面包屑 / 主区（左树 + 中编辑器 + 底终端）
// 与状态栏组装起来。替换旧 main.dart 的 IdeaLayout。
//
// 折叠状态（showProjectView / showTerminal）保留 StatefulWidget，因为它们
// 是纯 UI 状态、不涉及服务；未来接入 ToolWindow 全局布局时再迁移到 provider。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_area.dart';
import 'package:freeidea/project/project_view.dart';

import 'breadcrumb.dart';
import 'menu_bar.dart';
import 'split_layout.dart';
import 'status_bar.dart';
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
      backgroundColor: IdeColors.background,
      body: Column(
        children: [
          const TopMenuBar(),
          const Toolbar(),
          const Breadcrumb(),
          Expanded(child: _buildMainArea()),
          if (_showTerminal) _buildTerminalPanel(),
          const StatusBar(),
        ],
      ),
    );
  }

  Widget _buildMainArea() {
    final projectView = _ProjectToggle(
      visible: _showProjectView,
      onToggle: () => setState(() => _showProjectView = !_showProjectView),
      child: const ProjectView(),
    );
    return ResizableSplitRow(
      left: projectView,
      right: const EditorArea(),
    );
  }

  Widget _buildTerminalPanel() {
    return SizedBox(
      height: 150,
      child: Container(
        color: IdeColors.background,
        child: Column(
          children: [
            Container(
              height: 28,
              color: IdeColors.header,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  const Text(
                    'TERMINAL',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => setState(() => _showTerminal = false),
                    child: const Icon(Icons.close,
                        size: 14, color: Colors.white54),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    color: Colors.greenAccent,
                    fontSize: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('\$ cargo run'),
                      Text('Compiling freeidea v0.1.0...'),
                      Text('Finished dev [unoptimized + debuginfo] target(s)'),
                      SizedBox(height: 4),
                      Text(
                        '(Placeholder. Real PTY arrives in M3.)',
                        style: TextStyle(color: Colors.white24),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 折叠左侧 Project 时，用一个窄竖条按钮还原。
class _ProjectToggle extends StatelessWidget {
  final bool visible;
  final VoidCallback onToggle;
  final Widget child;

  const _ProjectToggle({
    required this.visible,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (visible) return child;
    return InkWell(
      onTap: onToggle,
      child: Container(
        width: 22,
        color: IdeColors.header,
        alignment: Alignment.center,
        child: RotatedBox(
          quarterTurns: 3,
          child: Text(
            'PROJECT',
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 1.2,
              color: Colors.white54,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
