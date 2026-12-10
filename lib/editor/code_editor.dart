// Buffer 驱动的代码编辑器（M2 step-3；M4-3 加 tree-sitter 语法高亮）。
//
// 职责：把 re_editor 控制器与 Rust buffer 绑定。
// - 装载：initState 用 editorService.getText(bufferId) 初始化控制器；
// - 回写（单向）：监听控制器变更 → 由 preValue 起算的 _lastText 与新文本做最小 diff →
//   调 service.edit 保持 buffer 为文本真源，并据返回的 dirty 更新 Tab 脏标记；
// - 撤销/重做：直接用 re_editor 内置快捷键（Ctrl+Z / Ctrl+Shift+Z），其结果同样经监听
//   回写 buffer，故 buffer 始终与视图一致（Rust 侧 buffer.undo/redo 作为内核能力保留）；
// - 语法高亮（M4-3）：编辑回写后 microtask 里调 psi.highlight(bufferId) 缓存 span，
//   CodeLineEditingController 的 spanBuilder 按行切片、按 kind 上色，窄区间覆盖宽区间。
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
import 'package:freeidea/services/psi_service.dart';

/// 持有当前挂载的编辑器控制器，供 Edit 菜单派发 undo/redo 与 find/replace。
///
/// 故意用一个可变普通对象（而非 StateProvider）：[EditorArea] 用 `ValueKey(path)`
/// 只渲染激活 Tab，同时只有一个编辑器挂载；而写 `StateProvider` 发生在 build 阶段
/// （initState/dispose）会被 Riverpod 禁止，改用普通字段赋值则随时安全。
class ActiveEditorRegistry {
  CodeLineEditingController? controller;
  CodeFindController? findController;
  CodeScrollController? scrollController;
}

final activeEditorRegistryProvider =
    Provider<ActiveEditorRegistry>((_) => ActiveEditorRegistry());

/// 把当前挂载编辑器的光标移到 [line]（0-based）并滚动至可见，供 Structure /
/// 面包屑跳转复用。未挂载编辑器（registry 为空）时为安全 no-op。
///
/// selection 直接设；makeVisible 需等布局完成，故放 post-frame 回调。
void revealEditorLine(ActiveEditorRegistry registry, int line, {int offset = 0}) {
  final controller = registry.controller;
  if (controller == null) return;
  controller.selection = CodeLineSelection.collapsed(index: line, offset: offset);
  final scroll = registry.scrollController;
  if (scroll == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    scroll.makeVisible(CodeLinePosition(index: line, offset: offset));
  });
}

/// 将全局 UTF-16 span 切到单行并按 kind 上色，返回包含同色连续子段合并后的 TextSpan。
///
/// 非 private 以便单测直接验证算法（无需挂载 widget、避开 re_editor 的 cursor
/// Timer.periodic 残留）。契约：
/// - [spans] 已按 `start` 升序、同起点 `end` 升序（Rust 侧 `psi::highlight` 已保证）；
/// - 逐 char 分配 kind，后写入者覆盖前者 → 窄区间自然抢宽区间的色；
/// - [fallback]：空行/空 spans 时的兵返（一般传 re_editor 给到的原 textSpan）。
TextSpan buildHighlightSpan({
  required int lineStartUtf16,
  required String lineText,
  required List<HighlightSpan> spans,
  required TextStyle baseStyle,
  required Color Function(HighlightKind) colorFor,
  TextSpan? fallback,
}) {
  final TextSpan fb = fallback ?? TextSpan(text: lineText, style: baseStyle);
  if (spans.isEmpty || lineText.isEmpty) return fb;
  final lineEnd = lineStartUtf16 + lineText.length;

  final kinds = List<HighlightKind?>.filled(lineText.length, null);
  for (final span in spans) {
    if (span.end <= lineStartUtf16) continue;
    if (span.start >= lineEnd) break; // 后续更靠后，跳出。
    final s = span.start > lineStartUtf16 ? span.start - lineStartUtf16 : 0;
    final e = span.end < lineEnd ? span.end - lineStartUtf16 : lineText.length;
    for (var i = s; i < e; i++) {
      kinds[i] = span.kind;
    }
  }

  final children = <InlineSpan>[];
  var i = 0;
  while (i < lineText.length) {
    final k = kinds[i];
    var j = i + 1;
    while (j < lineText.length && kinds[j] == k) {
      j++;
    }
    children.add(TextSpan(
      text: lineText.substring(i, j),
      style: k == null ? baseStyle : baseStyle.copyWith(color: colorFor(k)),
    ));
    i = j;
  }
  return TextSpan(children: children, style: baseStyle);
}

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
  late final CodeScrollController _scrollController;
  late final ActiveEditorRegistry _registry;
  late String _lastText;
  bool _disposed = false;

  /// 语法高亮 span 缓存（全局 UTF-16 code unit 偏移，按 start 升序 + 窄区间在后）；
  /// 空表示不着色（未知扩展名 / FFI 报错 / 尚未首刷）。
  List<HighlightSpan> _spans = const [];

  /// 每行的 UTF-16 起始偏移；长度 = 行数 + 1，`_lineStartsUtf16[i+1] - _lineStartsUtf16[i]`
  /// 是"行 i 内容 + 分隔符"的 utf16 长（末项 = 文本总长）。用 [_lastText] 同步刷新。
  List<int> _lineStartsUtf16 = const [0];

  @override
  void initState() {
    super.initState();
    final initial = ref.read(editorServiceProvider).getText(widget.bufferId);
    _controller = CodeLineEditingController(
      codeLines: initial.codeLines,
      spanBuilder: _buildSpan,
    );
    _findController = CodeFindController(_controller);
    _scrollController = CodeScrollController();
    _lastText = _controller.text;
    _lineStartsUtf16 = _computeLineStarts(_lastText);
    _controller.addListener(_onDocumentChanged);
    // 普通对象字段赋值，不属于"写 provider 状态"，initState 内安全。
    _registry = ref.read(activeEditorRegistryProvider);
    _registry.controller = _controller;
    _registry.findController = _findController;
    _registry.scrollController = _scrollController;
    // 首屏高亮放到 microtask，避免 FFI 同步 parse 拖慢 initState；同帧结束后再刷。
    scheduleMicrotask(_refreshHighlights);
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
      // markDirty / _refreshHighlights 都会写 provider 或 setState；而本回调由控制器
      // 监听触发，可能在 build/layout 阶段被同步调用（如装载/归一化文本时），此时改
      // provider 会被 Riverpod 禁止。用 microtask 推迟到本帧同步阶段结束后执行；dirty
      // 标志幂等，多次排队无害，_disposed 兜住卸载后仍排队的回调。
      scheduleMicrotask(() {
        if (_disposed) return;
        ref.read(editorTabsProvider.notifier).markDirty(widget.path, meta.dirty);
        _refreshHighlights();
      });
    } catch (e) {
      // 回写失败不应打断编辑（buffer 与视图将不一致，留待 M2 后续以事件流兜底）。
      // ignore: avoid_print
      print('buffer edit failed for ${widget.path}: $e');
    }
  }

  /// 拉取当前 buffer 的高亮 span 列表并触发 rebuild。
  /// FFI 同步调用，成本约 = 文本 parse + Query 扫描；大文件后续可加去抖/视口裁剪。
  void _refreshHighlights() {
    if (_disposed) return;
    List<HighlightSpan> spans;
    try {
      spans = ref.read(psiServiceProvider).highlight(widget.bufferId);
    } on PsiException catch (e) {
      // 着色失败静默降级为无高亮，不打断编辑；日志方便后续观察。
      // ignore: avoid_print
      print('psi highlight skipped for ${widget.path}: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _spans = spans;
      _lineStartsUtf16 = _computeLineStarts(_lastText);
    });
  }

  /// 按 '\n' 分隔累计每行 utf16 起点。末项 = 文本总长（末尾行之后）。
  static List<int> _computeLineStarts(String text) {
    final starts = <int>[0];
    var pos = 0;
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        pos++;
        starts.add(pos);
      } else {
        pos++;
      }
    }
    return starts;
  }

  /// re_editor 每行渲染入口——把全局 UTF-16 span 切到本行、按 kind 上色。
  /// 实际切片/填色算法抽到 [buildHighlightSpan] 供单测直接调用。
  TextSpan _buildSpan({
    required BuildContext context,
    required int index,
    required CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    if (_spans.isEmpty) return textSpan;
    if (index < 0 || index + 1 > _lineStartsUtf16.length) return textSpan;
    return buildHighlightSpan(
      lineStartUtf16: _lineStartsUtf16[index],
      lineText: codeLine.text,
      spans: _spans,
      baseStyle: style,
      colorFor: (k) => _colorFor(context.ide, k),
      fallback: textSpan,
    );
  }

  static Color _colorFor(IdePalette ide, HighlightKind k) {
    return switch (k) {
      HighlightKind.comment => ide.syntaxComment,
      HighlightKind.string => ide.syntaxString,
      HighlightKind.number => ide.syntaxNumber,
      HighlightKind.keyword => ide.syntaxKeyword,
      HighlightKind.type => ide.syntaxType,
      HighlightKind.function => ide.syntaxFunction,
      HighlightKind.variable => ide.syntaxVariable,
      HighlightKind.constant => ide.syntaxConstant,
      HighlightKind.operator_ => ide.syntaxOperator,
      HighlightKind.punctuation => ide.syntaxPunctuation,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _controller.removeListener(_onDocumentChanged);
    // 仅当注册表仍指向本实例时才置空，避免切 Tab 误清新实例。
    if (_registry.findController == _findController) {
      _registry.findController = null;
    }
    if (_registry.scrollController == _scrollController) {
      _registry.scrollController = null;
    }
    if (_registry.controller == _controller) {
      _registry.controller = null;
    }
    _findController.dispose();
    _scrollController.dispose();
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
        scrollController: _scrollController,
        indicatorBuilder: (context, controller, chunkController, notifier) =>
            _buildIndicator(controller, notifier, fontSize, ide),
        findController: _findController,
        findBuilder: (context, findController, readonly) => IdeaFindBar(
          controller: findController,
          readOnly: readonly,
        ),
        style: CodeEditorStyle(
          fontFamily: IdeFonts.editor,
          fontFamilyFallback: IdeFonts.cjkFallback,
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
          fontFamilyFallback: IdeFonts.cjkFallback,
          fontSize: fontSize,
          height: IdeFonts.editorLineHeight,
          color: ide.gutter,
        ),
        focusedTextStyle: TextStyle(
          fontFamily: IdeFonts.editor,
          fontFamilyFallback: IdeFonts.cjkFallback,
          fontSize: fontSize,
          height: IdeFonts.editorLineHeight,
          color: ide.gutterActive,
        ),
      ),
    );
  }
}
