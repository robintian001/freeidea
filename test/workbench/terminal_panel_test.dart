// M3 收尾：多终端会话（provider 层）+ 面板宿主（渲染层）测试。
// 全程用 FakeTerminalService，不触真 FFI。
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/terminal_service.dart';
import 'package:freeidea/workbench/terminal_panel.dart';
import 'package:freeidea/workbench/terminal_sessions.dart';

import '../support/fake_terminal_service.dart';

ProviderContainer _container(FakeTerminalService fake) => ProviderContainer(
      overrides: [
        terminalServiceProvider.overrideWithValue(fake),
        projectRootProvider.overrideWith((_) => '/fake/root'),
      ],
    );

void main() {
  group('terminalSessionsProvider', () {
    test('newSession starts a PTY at project root and activates it', () {
      final fake = FakeTerminalService();
      final c = _container(fake);
      addTearDown(c.dispose);

      c.read(terminalSessionsProvider.notifier).newSession();
      final st = c.read(terminalSessionsProvider);
      expect(st.sessions.length, 1);
      expect(st.activeIndex, 0);
      expect(fake.startedCwds, ['/fake/root']);
      expect(fake.lastController, isNotNull, reason: '应已订阅输出流');
    });

    test('multiple sessions get unique titles; setActive switches', () {
      final fake = FakeTerminalService();
      final c = _container(fake);
      addTearDown(c.dispose);
      final n = c.read(terminalSessionsProvider.notifier);

      n.newSession();
      n.newSession();
      expect(
        c.read(terminalSessionsProvider).sessions.map((s) => s.title),
        ['Terminal 1', 'Terminal 2'],
      );

      n.setActive(c.read(terminalSessionsProvider).sessions.first.key);
      expect(c.read(terminalSessionsProvider).activeIndex, 0);
    });

    test('closeSession kills PTY and reassigns active', () {
      final fake = FakeTerminalService();
      final c = _container(fake);
      addTearDown(c.dispose);
      final n = c.read(terminalSessionsProvider.notifier);

      n.newSession(); // id 1
      n.newSession(); // id 2 (active)
      final firstKey = c.read(terminalSessionsProvider).sessions.first.key;
      n.closeSession(firstKey);

      expect(fake.killed, [1]);
      final st = c.read(terminalSessionsProvider);
      expect(st.sessions.length, 1);
      expect(st.active!.title, 'Terminal 2');
    });

    test('feeding PTY bytes into a live session model is safe', () {
      final fake = FakeTerminalService();
      final c = _container(fake);
      addTearDown(c.dispose);
      c.read(terminalSessionsProvider.notifier).newSession();

      final session = c.read(terminalSessionsProvider).active!;
      fake.lastController!
          .add(Uint8List.fromList(utf8.encode('hello\r\n\$ ')));
      expect(() => session.model.write(''), returnsNormally);
    });

    test('container dispose kills all live sessions', () {
      final fake = FakeTerminalService();
      final c = _container(fake);
      c.read(terminalSessionsProvider.notifier).newSession();
      c.read(terminalSessionsProvider.notifier).newSession();

      c.dispose();
      expect(fake.killed, [1, 2]);
    });
  });

  testWidgets('host auto-opens one session; + adds another', (tester) async {
    final fake = FakeTerminalService();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        terminalServiceProvider.overrideWithValue(fake),
        projectRootProvider.overrideWith((_) => '/fake/root'),
      ],
      child: MaterialApp(
        theme: freeideaDarkTheme(),
        home: Scaffold(
          body: SizedBox(
            height: 200,
            child: TerminalPanelHost(onCollapse: () {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(fake.startedCwds.length, 1);
    expect(find.byType(TerminalView), findsOneWidget);
    expect(find.text('Terminal 1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(fake.startedCwds.length, 2);
    expect(find.text('Terminal 1'), findsOneWidget);
    expect(find.text('Terminal 2'), findsOneWidget);
    // 只渲染当前激活会话；后台会话靠 provider 里的模型保活（订阅独立于视图）。
    expect(find.byType(TerminalTabView), findsOneWidget);
    expect(find.byType(TerminalView), findsOneWidget);
  });
}
