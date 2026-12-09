// 代码编辑器 Widget（re_editor 0.8.0 封装）。
//
// 从 lib/widgets/code_editor.dart 迁移至 lib/editor/，与 project 侧解耦。
// M1 只做单实例静态展示；M2 加 Tab 管理 + BufferHandle 绑定的实时编辑。
import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart';
// TODO: 接入 CustomPainter / Overlay 高亮渲染层后，再引入 highlight 包并恢复高亮逻辑。

class CodeEditorWidget extends StatefulWidget {
  final String initialCode;
  final String language; // e.g., 'rust', 'python'

  const CodeEditorWidget({
    super.key,
    required this.initialCode,
    required this.language,
  });

  @override
  State<CodeEditorWidget> createState() => _CodeEditorWidgetState();
}

class _CodeEditorWidgetState extends State<CodeEditorWidget> {
  late CodeLineEditingController _controller;

  @override
  void initState() {
    super.initState();
    // re_editor 0.8.0: 使用工厂构造 fromText 替代旧版 NotifierController(text: ...)
    _controller = CodeLineEditingController.fromText(widget.initialCode);
  }

  @override
  void didUpdateWidget(covariant CodeEditorWidget old) {
    super.didUpdateWidget(old);
    // 上层切 Tab / 换文件时同步文本；M2 会改成 BufferHandle 事件驱动。
    if (old.initialCode != widget.initialCode) {
      _controller.text = widget.initialCode;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CodeEditor(
      controller: _controller,
      style: const CodeEditorStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 14,
        fontHeight: 1.5,
        textColor: Colors.white,
        // re_editor 0.8.0 的 CodeEditorStyle 无 lineNumberStyle 字段，
        // 行号宽度/颜色通过 indicatorBuilder 自定义（此处使用默认值）。
      ),
    );
  }
}
