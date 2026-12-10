// Structure 工具窗口（M4-4c）：列出当前激活文件里的符号，点击跳行。
//
// 数据源：editorTabsProvider（活动 buffer）→ psiServiceProvider.symbols(bufferId)。
// 跳转：revealEditorLine(activeEditorRegistry, line) —— 设 re_editor 选区并滚动可见。
//
// 刷新策略：监听 editorTabsProvider（切 Tab / 脏标记变化）→ microtask 里同步 FFI 取
// 符号再 setState；避开在 build 阶段直接做 FFI/setState。取符号失败静默降级为空列表。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/services/psi_service.dart';
import 'package:freeidea/workbench/tool_window.dart';

/// Structure 面板的一行：一个符号 + 缩进层级（0=顶层，1=成员）。
@immutable
class StructureRow {
  final Symbol symbol;
  final int indent;

  const StructureRow({required this.symbol, this.indent = 0});

  String get name => symbol.name;
  SymbolKind get kind => symbol.kind;
  int get line => symbol.line;
}

/// 把扁平符号列表按「顶层符号 + 其成员」分组，产渲染行序（纯函数，便于单测）。
///
/// 输入约定为按行升序（Rust 侧已保证）。成员的 container 命中某个顶层符号名 → 归到
/// 其下缩进一级；container 找不到对应顶层（少见）→ 作为顶层行输出，保证不丢符号。
List<StructureRow> buildStructureRows(List<Symbol> symbols) {
  final tops = symbols.where((s) => s.container == null).toList();
  final topNames = tops.map((s) => s.name).toSet();
  final rows = <StructureRow>[];
  for (final t in tops) {
    rows.add(StructureRow(symbol: t));
    for (final k in symbols.where((s) => s.container == t.name)) {
      rows.add(StructureRow(symbol: k, indent: 1));
    }
  }
  // 孤儿成员：所属容器没有对应的顶层符号（如仅有 impl 无 struct 声明），兜底顶层输出。
  for (final s in symbols) {
    final c = s.container;
    if (c != null && !topNames.contains(c)) {
      rows.add(StructureRow(symbol: s));
    }
  }
  return rows;
}

/// 符号类别 → 图标。未知（理论不达）回落为点。
IconData structureIconFor(SymbolKind kind) => switch (kind) {
      SymbolKind.function => Icons.code,
      SymbolKind.method => Icons.login,
      SymbolKind.struct => Icons.category_outlined,
      SymbolKind.enum_ => Icons.list_alt,
      SymbolKind.trait => Icons.vertical_align_center,
      SymbolKind.field => Icons.text_fields,
      SymbolKind.constant => Icons.push_pin_outlined,
      SymbolKind.namespace => Icons.folder_outlined,
    };

class StructurePanel extends ConsumerStatefulWidget {
  final VoidCallback? onClose;

  const StructurePanel({super.key, this.onClose});

  @override
  ConsumerState<StructurePanel> createState() => _StructurePanelState();
}

class _StructurePanelState extends ConsumerState<StructurePanel> {
  List<StructureRow> _rows = const [];
  String? _fileName;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_refresh);
  }

  /// 从活动 Tab 的 buffer 取符号并重算行序。FFI 同步，放微任务避免卡当前帧。
  void _refresh() {
    if (!mounted) return;
    final active = ref.read(editorTabsProvider).active;
    if (active == null) {
      if (mounted) setState(() { _rows = const []; _fileName = null; });
      return;
    }
    setState(() => _loading = true);
    List<Symbol> symbols;
    try {
      symbols = ref.read(psiServiceProvider).symbols(active.bufferId);
    } on PsiException catch (e) {
      // ignore: avoid_print
      print('structure symbols skipped for ${active.path}: $e');
      symbols = const [];
    }
    if (!mounted) return;
    setState(() {
      _rows = buildStructureRows(symbols);
      _fileName = active.name;
      _loading = false;
    });
  }

  void _onTapRow(StructureRow row) {
    revealEditorLine(ref.read(activeEditorRegistryProvider), row.line);
  }

  @override
  Widget build(BuildContext context) {
    // 切 Tab / 编辑改脏 → 重取符号。listen 在 build 里合法，回调在 provider 变更后触发。
    ref.listen(editorTabsProvider, (previous, next) => scheduleMicrotask(_refresh));
    final ide = context.ide;
    return ToolWindow(
      title: 'Structure',
      subtitle: _fileName,
      onClose: widget.onClose,
      child: _rows.isEmpty
          ? _buildEmpty(ide)
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: _rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 1),
              itemBuilder: (context, i) => _buildRow(_rows[i], ide),
            ),
    );
  }

  Widget _buildEmpty(IdePalette ide) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _loading ? 'Indexing…' : 'No symbols in the current file',
          textAlign: TextAlign.center,
          style: TextStyle(color: ide.textMuted, fontSize: 12),
        ),
      ),
    );
  }

  Widget _buildRow(StructureRow row, IdePalette ide) {
    return InkWell(
      onTap: () => _onTapRow(row),
      child: Padding(
        padding: EdgeInsets.only(
          left: 8.0 + row.indent * 16,
          right: 10,
          top: 4,
          bottom: 4,
        ),
        child: Row(
          children: [
            Icon(structureIconFor(row.kind), size: 15, color: ide.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ide.textPrimary,
                  fontSize: 13,
                  fontFamily: IdeFonts.editor,
                ),
              ),
            ),
            Text(
              '${row.line + 1}',
              style: TextStyle(color: ide.textFaint, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
