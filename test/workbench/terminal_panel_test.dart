// TerminalPanel 生命周期测试（不触真 FFI，用 FakeTerminalService）。
//
// 验证：首帧后按项目根起会话、订阅输出、把字节喂进 xterm 不抛异常、
// 卸载时 kill 会话。xterm 用 canvas 绘字，不断言具体文本，只锁接线与时序。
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

import '../support/fake_terminal_service.dart';

Widget _host(FakeTerminalService fake, {bool show = true}) => ProviderScope(
      overrides: [
        terminalServiceProvider.overrideWithValue(fake),
        projectRootProvider.overrideWith((_) => '/fake/root'),
      ],
      child: MaterialApp(
        theme: freeideaDarkTheme(),
        home: Scaffold(
          body: show
              ? const SizedBox(
                  width: 480,
                  height: 240,
                  child: TerminalPanel(),
                )
              : const SizedBox(width: 480, height: 240),
        ),
      ),
    );

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.window.physicalSizeTestValue = const Size(800, 600);
    binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(binding.window.clearPhysicalSizeTestValue);
    addTearDown(binding.window.clearDevicePixelRatioTestValue);
  });

  testWidgets('starts a session at project root and renders TerminalView',
      (tester) async {
    final fake = FakeTerminalService();
    await tester.pumpWidget(_host(fake));
    await tester.pumpAndSettle();

    expect(fake.startedCwds, ['/fake/root']);
    expect(fake.lastController, isNotNull, reason: '应已订阅输出流');
    expect(find.byType(TerminalView), findsOneWidget);
  });

  testWidgets('feeding PTY bytes renders without throwing', (tester) async {
    final fake = FakeTerminalService();
    await tester.pumpWidget(_host(fake));
    await tester.pumpAndSettle();

    fake.lastController!
        .add(Uint8List.fromList(utf8.encode('hello from pty\r\n\$ ')));
    await tester.pumpAndSettle();

    // 无异常即视为通过（xterm 以 canvas 绘字，find.text 不适用）。
    expect(tester.takeException(), isNull);
  });

  testWidgets('kills the session on dispose', (tester) async {
    final fake = FakeTerminalService();
    await tester.pumpWidget(_host(fake));
    await tester.pumpAndSettle();
    expect(fake.killed, isEmpty);

    // 同一 ProviderScope 内切换 child 触发 TerminalPanel 卸载（不动 overrides）。
    await tester.pumpWidget(_host(fake, show: false));
    await tester.pumpAndSettle();

    expect(fake.killed, hasLength(1));
  });
}
