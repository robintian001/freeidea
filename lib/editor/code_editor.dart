// Buffer 驱动的代码编辑器（M2 step-3）。
//
// 职责：把 re_editor 控制器与 Rust buffer 绑定。
// - 装载：initState 用 editorService.getText(bufferId) 初始化控制器；
// - 回写（单向）：监听控制器变更 → 由 preValue 起算的 _lastText 与新文本做最小 diff →
//   调 service.edit 保持 buffer 为文本真源，并据返回的 dirty 更新 Tab 脏标记；
// - 撤销/重做：直接用 re_editor 内置快捷键（Ctrl+Z / Ctrl+Shift+Z），其结果同样经监听
//   回写 buffer，故 buffer 始终与视图一致（Rust 侧 buffer.undo/redo 作为内核能力保留）。
//
// 上层用 ValueKey(path) 包裹本 Widget：切 Tab 即重建控制器并从 buffer 重新装载，
// 天然保证跨 Tab 切换不丢内容（内容已存于 buffer）。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:re_editor/re_editor.dart';

import 'package:freeidea/app/settings.dart';
import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/editor/find_bar.dart';
import 'package:freeidea/editor/text_diff.dart';
import 'package:freeidea/services/editor_service.dart';

/// 持有当前挂载的编辑器控制器，供 Edit 菜单派发 undo/redo 与 find/replace。
///
/// 故意用一个可变普通对象（而非 StateProvider）：[EditorArea] 用 `ValueKey(path)`
/// 只渲染激活 Tab，同时只有一个编辑器挂载；而写 `StateProvider` 发生在 build 阶段
/// （initState/dispose）会被 Riverpod 禁止，改用普通字段赋值则随时安全。
class ActiveEditorRegistry {
  CodeLineEditingController? controller;
  CodeFindController? findController;
}

final activeEditorRegistryProvider =
    Provider<ActiveEditorRegistry>((_) => ActiveEditorRegistry());

class CodeEditorWidget extends ConsumerStatefulWidget {
  final int bufferId;
  final String path;

  const CodeEditorWidget({
    super.key,
    required this.bufferId,
    required this.path,
  });

  @override
  ConsumerState<CodeEditorWidget> createState() => _CodeEditorWidgetState();
}

class _CodeEditorWidgetState extends ConsumerState<CodeEditorWidget> {
  late final CodeLineEditingController _controller;
  late final CodeFindController _findController;
  late final ActiveEditorRegistry _registry;
  late String _lastText;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(editorServiceProvider).getText(widget.bufferId);
    _controller = CodeLineEditingController.fromText(initial);
    _findController = CodeFindController(_controller);
    _lastText = initial;
    _controller.addListener(_onDocumentChanged);
    // 普通对象字段赋值，不属于“写 provider 状态”，initState 内安全。
    _registry = ref.read(activeEditorRegistryProvider);
    _registry.controller = _controller;
    _registry.findController = _findController;
  }

  void _onDocumentChanged() {
    if (_disposed) return;
    final newText = _controller.text;
    if (newText == _lastText) return;
    final delta = TextDiff.compute(_lastText, newText);
    _lastText = newText;
    if (delta.isNoop) return;
    try {
      final meta = ref.read(editorServiceProvider).edit(
            widget.bufferId,
            EditRange(
              delta.startLine,
              delta.startCol,
              delta.endLine,
              delta.endCol,
            ),
            delta.inserted,
          );
      // markDirty 会写 editorTabsProvider 状态；而本回调由控制器监听触发，可能在
      // build/layout 阶段被同步调用（如装载/归一化文本时），此时改 provider 会被
      // Riverpod 禁止。用 microtask 推迟到本帧同步阶段结束后执行；dirty 标志幂等，
      // 多次排队无害，_disposed 兜住卸载后仍排队的回调。
      scheduleMicrotask(() {
        if (_disposed) return;
        ref
            .read(editorTabsProvider.notifier)
            .markDirty(widget.path, meta.dirty);
      });
    } catch (e) {
      // 回写失败不应打断编辑（buffer 与视图将不一致，留待 M2 后续以事件流兜底）。
      // ignore: avoid_print
      print('buffer edit failed for ${widget.path}: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _controller.removeListener(_onDocumentChanged);
    // 仅当注册表仍指向本实例时才置空，避免切 Tab 误清新实例。
    if (_registry.findController == _findController) {
      _registry.findController = null;
    }
    if (_registry.controller == _controller) {
      _registry.controller = null;
    }
    _findController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 监听设置字号，改了即时重建编辑器（行号栏同步）。
    final fontSize = ref.watch(editorFontSizeProvider);
    final ide = context.ide;
    return Container(
      color: ide.background,
      child: CodeEditor(
        controller: _controller,
        indicatorBuilder: (context, controller, chunkController, notifier) =>
            _buildIndicator(controller, notifier, fontSize, ide),
        findController: _findController,
        findBuilder: (context, findController, readonly) => IdeaFindBar(
          controller: findController,
          readOnly: readonly,
        ),
        style: CodeEditorStyle(
          fontFamily: IdeFonts.editor,
          fontSize: fontSize,
          fontHeight: IdeFonts.editorLineHeight,
          textColor: ide.textPrimary,
          backgroundColor: ide.background,
          selectionColor: ide.selection,
          highlightColor: ide.currentLine,
          cursorColor: ide.accent,
          cursorLineColor: ide.borderSubtle,
        ),
      ),
    );
  }

  /// New UI 行号栏：编辑器底色 + 冷灰行号（当前行提亮），右侧靠 highlightColor 区分当前行。
  Widget _buildIndicator(
    CodeLineEditingController controller,
    CodeIndicatorValueNotifier notifier,
    double fontSize,
    IdePalette ide,
  ) {
    return Container(
      color: ide.background,
      padding: const EdgeInsets.only(left: 12, right: 10),
      alignment: Alignment.centerRight,
      child: DefaultCodeLineNumber(
        controller: controller,
        notifier: notifier,
        minNumberCount: 2,
        textStyle: TextStyle(
          fontFamily: IdeFonts.editor,
          fontSize: fontSize,
          height: IdeFonts.editorLineHeight,
          color: ide.gutter,
        ),
        focusedTextStyle: TextStyle(
          fontFamily: IdeFonts.editor,
          fontSize: fontSize,
          height: IdeFonts.editorLineHeight,
          color: ide.gutterActive,
        ),
      ),
    );
  }
}
