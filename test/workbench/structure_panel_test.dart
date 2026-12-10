// Structure 面板测试（M4-4c）。
//
// 分两层：
// 1) buildStructureRows 纯函数——分组 / 缩进 / 孤儿兜底，无需挂 widget；
// 2) StructurePanel 渲染冒烟——用假 EditorService 造活动 Tab、假 PsiService 喂符号，
//    断言符号名渲染出、点击不崩（无挂载编辑器时 registry.controller 为 null，跳转安全 no-op）。
//    刻意不挂真实 CodeEditor，避开 re_editor cursor Timer.periodic 的 pending-timers 断言。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/services/editor_service.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/psi_service.dart';
import 'package:freeidea/workbench/structure_panel.dart';

import '../support/fake_editor_service.dart';
import '../support/fake_psi_service.dart';

Symbol _s(String name, SymbolKind kind, int line, {String? container}) =>
    Symbol(name: name, kind: kind, line: line, container: container);

void main() {
  group('buildStructureRows', () {
    test('groups members under their top-level container with indent', () {
      final rows = buildStructureRows([
        _s('Config', SymbolKind.struct, 0),
        _s('port', SymbolKind.field, 1, container: 'Config'),
        _s('new', SymbolKind.method, 4, container: 'Config'),
        _s('main', SymbolKind.function, 6),
      ]);
      expect(
        rows.map((r) => (r.name, r.indent)).toList(),
        [
          ('Config', 0),
          ('port', 1),
          ('new', 1),
          ('main', 0),
        ],
      );
    });

    test('orphan member (no matching top-level) rendered at top level', () {
      final rows = buildStructureRows([
        _s('helper', SymbolKind.method, 3, container: 'Ghost'),
      ]);
      expect(rows.length, 1);
      expect(rows.first.name, 'helper');
      expect(rows.first.indent, 0);
    });

    test('empty input yields no rows', () {
      expect(buildStructureRows(const []), isEmpty);
    });
  });

  group('StructurePanel widget', () {
    testWidgets('renders symbols of the active tab', (tester) async {
      final editor = FakeEditorService({'/x.rs': 'struct Config { port: u16 }'});
      final psi = FakePsiService(symbolMap: {
        1: [
          _s('Config', SymbolKind.struct, 0),
          _s('port', SymbolKind.field, 1, container: 'Config'),
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            editorServiceProvider.overrideWithValue(editor),
            psiServiceProvider.overrideWithValue(psi),
            projectRootProvider.overrideWith((_) => '/x'),
          ],
          child: MaterialApp(
            theme: freeideaDarkTheme(),
            home: Scaffold(
              body: _Boot(
                openPath: '/x.rs',
                child: const StructurePanel(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Structure'), findsOneWidget);
      expect(find.text('Config'), findsOneWidget);
      expect(find.text('port'), findsOneWidget);
      // 成员行号 chip（1-based）。
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('tap a row is a safe no-op without a mounted editor',
        (tester) async {
      final editor = FakeEditorService({'/x.rs': 'fn main() {}'});
      final psi = FakePsiService(symbolMap: {
        1: [_s('main', SymbolKind.function, 0)],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            editorServiceProvider.overrideWithValue(editor),
            psiServiceProvider.overrideWithValue(psi),
            projectRootProvider.overrideWith((_) => '/x'),
          ],
          child: MaterialApp(
            theme: freeideaDarkTheme(),
            home: Scaffold(
              body: _Boot(openPath: '/x.rs', child: const StructurePanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('main'));
      await tester.pump();
      // 无异常即通过（registry.controller 为 null → revealEditorLine no-op）。
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty when no active editor tab', (tester) async {
      final editor = FakeEditorService(const {});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            editorServiceProvider.overrideWithValue(editor),
            psiServiceProvider.overrideWithValue(FakePsiService()),
            projectRootProvider.overrideWith((_) => '/x'),
          ],
          child: MaterialApp(
            theme: freeideaDarkTheme(),
            home: const Scaffold(body: StructurePanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No symbols in the current file'), findsOneWidget);
    });
  });
}

/// 在首帧后打开 [openPath] 造一个活动 Tab，然后渲染 [child]。
class _Boot extends ConsumerStatefulWidget {
  final String openPath;
  final Widget child;
  const _Boot({required this.openPath, required this.child});

  @override
  ConsumerState<_Boot> createState() => _BootState();
}

class _BootState extends ConsumerState<_Boot> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(editorTabsProvider.notifier).openFile(widget.openPath);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
