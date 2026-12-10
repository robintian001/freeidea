// 编辑器内查找 / 替换栏（M2.5 体验打磨）。
//
// 复用 re_editor 的 CodeFindController 引擎（匹配、上/下条、替换、替换全部、大小写、
// 正则、选区跳转全部内置），此处仅重绘为 IntelliJ IDEA New UI 观感。
//
// 关键范式（对齐 re_editor 官方 example/lib/find.dart）：本 widget 由 CodeEditor 的
// findBuilder 始终返回，靠 controller.value 是否为 null 自隐藏——
//   · value == null 时 preferredSize.height=0 且 build 返回 SizedBox.shrink，
//     于是既不给编辑区加顶部 padding，又保留内置 Ctrl+F / Ctrl+H / Esc 快捷键
//     （CodeEditor 仅在 findBuilder 返回非 null 时才把 findController 交给快捷键系统）。
import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart';

import 'package:freeidea/app/theme.dart';

class IdeaFindBar extends StatelessWidget implements PreferredSizeWidget {
  final CodeFindController controller;
  final bool readOnly;

  const IdeaFindBar({
    super.key,
    required this.controller,
    this.readOnly = false,
  });

  static const double _rowHeight = 34;
  static const double _panelWidth = 420;

  @override
  Size get preferredSize => Size(
        double.infinity,
        controller.value == null
            ? 0
            : _rowHeight * (controller.value!.replaceMode ? 2 : 1) + 12,
      );

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    if (value == null) return const SizedBox.shrink();
    final ide = context.ide;
    return Container(
      margin: const EdgeInsets.only(top: 4, right: 12),
      alignment: Alignment.topRight,
      height: preferredSize.height,
      child: LayoutBuilder(builder: (context, constraints) {
        // 面板宽随可用空间夹紧，窄窗口不溢出（max 420）。
        final double panelWidth =
            constraints.maxWidth.isFinite
                ? (constraints.maxWidth < _panelWidth
                    ? constraints.maxWidth
                    : _panelWidth)
                : _panelWidth;
        return Align(
          alignment: Alignment.topRight,
          child: SizedBox(
            width: panelWidth,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: ide.header,
                borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
                border: Border.all(color: ide.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildFindRow(value, ide),
                  if (value.replaceMode) _buildReplaceRow(value, ide),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildFindRow(CodeFindValue value, IdePalette ide) {
    final result = value.result == null
        ? (value.option.pattern.isEmpty ? '' : 'no results')
        : '${value.result!.index + 1}/${value.result!.matches.length}';
    final hasMatch = value.result != null && value.result!.matches.isNotEmpty;
    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          Expanded(child: _input(
            controller: controller.findInputController,
            focusNode: controller.findInputFocusNode,
            hint: 'Find',
            onSubmit: () => controller.nextMatch(),
            ide: ide,
            suffix: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _toggleText('Aa', value.option.caseSensitive,
                    () => controller.toggleCaseSensitive(), ide),
                _toggleText('.*', value.option.regex,
                    () => controller.toggleRegex(), ide),
              ],
            ),
          )),
          SizedBox(
            width: 60,
            child: Text(
              result,
              textAlign: TextAlign.center,
              style: TextStyle(color: ide.textMuted, fontSize: 12),
            ),
          ),
          _icon(Icons.arrow_upward, 'Previous',
              hasMatch ? () => controller.previousMatch() : null, ide),
          _icon(Icons.arrow_downward, 'Next',
              hasMatch ? () => controller.nextMatch() : null, ide),
          if (!readOnly)
            _icon(Icons.swap_vert, 'Toggle Replace Mode',
                () => controller.toggleMode(), ide),
          _icon(Icons.close, 'Close', () => controller.close(), ide),
        ],
      ),
    );
  }

  Widget _buildReplaceRow(CodeFindValue value, IdePalette ide) {
    final hasMatch = value.result != null && value.result!.matches.isNotEmpty;
    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          Expanded(child: _input(
            controller: controller.replaceInputController,
            focusNode: controller.replaceInputFocusNode,
            hint: 'Replace',
            onSubmit: () => controller.replaceMatch(),
            ide: ide,
          )),
          _icon(Icons.shortcut, 'Replace',
              hasMatch ? () => controller.replaceMatch() : null, ide),
          _icon(Icons.all_inclusive, 'Replace All',
              hasMatch ? () => controller.replaceAllMatches() : null, ide),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    required VoidCallback onSubmit,
    required IdePalette ide,
    Widget? suffix,
  }) {
    return SizedBox(
      height: _rowHeight - 8,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        maxLines: 1,
        style: TextStyle(color: ide.textPrimary, fontSize: 13),
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onSubmit(),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: TextStyle(color: ide.textMuted, fontSize: 13),
          filled: true,
          fillColor: ide.controls,
          suffixIcon: suffix == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: suffix,
                ),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: _inputBorder(ide),
          enabledBorder: _inputBorder(ide),
          focusedBorder: _inputBorder(ide, color: ide.accent),
        ),
      ),
    );
  }

  OutlineInputBorder _inputBorder(IdePalette ide, {Color? color}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      gapPadding: 0,
      borderSide: BorderSide(color: color ?? ide.borderSubtle),
    );
  }

  Widget _toggleText(
      String label, bool checked, VoidCallback onTap, IdePalette ide) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: checked ? ide.accent : ide.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon(IconData icon, String tooltip, VoidCallback? onTap, IdePalette ide) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      iconSize: 16,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: EdgeInsets.zero,
      splashRadius: 16,
      icon: Icon(
        icon,
        color: onTap == null ? ide.textFaint : ide.textSecondary,
      ),
    );
  }
}
