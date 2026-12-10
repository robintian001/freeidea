// 可拖拽的水平分栏（左固定 / 右填充 / 中间分隔条可拖）。
//
// M1 只服务 workbench 的 "Project 侧栏 | 编辑器 | (未来右侧面板)" 场景；
// M2 起会加垂直分栏复用同一 [SplitDivider]。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';

class ResizableSplitRow extends StatefulWidget {
  final Widget left;
  final Widget right;
  final double initialLeftWidth;
  final double minLeftWidth;
  final double maxLeftWidth;
  final double dividerWidth;

  const ResizableSplitRow({
    super.key,
    required this.left,
    required this.right,
    this.initialLeftWidth = 250,
    this.minLeftWidth = 140,
    this.maxLeftWidth = 600,
    this.dividerWidth = 4,
  });

  @override
  State<ResizableSplitRow> createState() => _ResizableSplitRowState();
}

class _ResizableSplitRowState extends State<ResizableSplitRow> {
  late double _leftWidth;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _leftWidth = widget.initialLeftWidth;
  }

  void _onDragUpdate(DragUpdateDetails d) {
    setState(() {
      _leftWidth = (_leftWidth + d.delta.dx)
          .clamp(widget.minLeftWidth, widget.maxLeftWidth);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: _leftWidth, child: widget.left),
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => setState(() => _dragging = true),
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: (_) => setState(() => _dragging = false),
            child: Container(
              width: widget.dividerWidth,
              color: _dragging
                  ? IdeColors.accent
                  : IdeColors.panel,
            ),
          ),
        ),
        Expanded(child: widget.right),
      ],
    );
  }
}
