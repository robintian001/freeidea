// 集成终端面板（M3）。
//
// 数据流：Rust portable-pty 起 shell → frb Stream<Uint8List> → utf8 流式解码
// → xterm.dart 的 Terminal.write；键盘输入经 TerminalView 触发 terminal.onOutput
// → service.write 回写 PTY；面板尺寸变化经 terminal.onResize → service.resize。
//
// 用 ConsumerStatefulWidget（idea_shell 本身是纯 StatefulWidget 无 ref）。首帧后
// 再 start，以便 xterm 已完成布局、viewWidth/viewHeight 有值作为 PTY 初始尺寸。
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/terminal_service.dart';

class TerminalPanel extends ConsumerStatefulWidget {
  const TerminalPanel({super.key});

  @override
  ConsumerState<TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends ConsumerState<TerminalPanel> {
  final Terminal _terminal = Terminal(maxLines: 10000);
  final TerminalController _controller = TerminalController();
  StreamSubscription<String>? _sub;
  int? _sessionId;
  TerminalService? _service;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // 首帧后 viewWidth/viewHeight 才有效，用它作 PTY 初始尺寸。
    WidgetsBinding.instance.endOfFrame.then((_) {
      if (mounted) _start();
    });
  }

  void _start() {
    if (_started || _sessionId != null) return;
    _started = true;
    final service = ref.read(terminalServiceProvider);
    final cwd = ref.read(projectRootProvider);
    try {
      final id = service.start(
        cwd: cwd,
        rows: _terminal.viewHeight,
        cols: _terminal.viewWidth,
      );
      _sessionId = id;
      _service = service;
      _terminal.onOutput = (data) => service.write(id, utf8.encode(data));
      _terminal.onResize = (w, h, pw, ph) => service.resize(id, h, w);
      _sub = service
          .output(id)
          .cast<List<int>>()
          .transform(const Utf8Decoder())
          .listen(
        _terminal.write,
        onError: (Object e) => _terminal.write('\n[terminal error] $e\n'),
      );
    } on TerminalException catch (e) {
      _terminal.write('Failed to start shell: $e\n');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _terminal.onOutput = null;
    _terminal.onResize = null;
    final id = _sessionId;
    final service = _service;
    // 用 start 时捕获的 service 直接 kill（dispose 阶段不宜再 ref.read provider）。
    if (id != null && service != null) {
      try {
        service.kill(id);
      } catch (_) {
        // 关闭失败无需打扰（会话多半已随进程结束）。
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TerminalView(
      _terminal,
      controller: _controller,
      autofocus: true,
      theme: _terminalTheme(context.ide),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    );
  }

  /// 用 ide 调色板搭终端主题（背景/前景/光标/选区跟随 light/dark），
  /// 16 色 ANSI 沿用 xterm 内置暗色调色板（避免在组件里写 Color 字面量）。
  static TerminalTheme _terminalTheme(IdePalette ide) {
    const base = TerminalThemes.defaultTheme;
    return TerminalTheme(
      cursor: ide.accent,
      selection: ide.selection,
      foreground: ide.textPrimary,
      background: ide.background,
      black: base.black,
      red: base.red,
      green: base.green,
      yellow: base.yellow,
      blue: base.blue,
      magenta: base.magenta,
      cyan: base.cyan,
      white: base.white,
      brightBlack: base.brightBlack,
      brightRed: base.brightRed,
      brightGreen: base.brightGreen,
      brightYellow: base.brightYellow,
      brightBlue: base.brightBlue,
      brightMagenta: base.brightMagenta,
      brightCyan: base.brightCyan,
      brightWhite: base.brightWhite,
      searchHitBackground: base.searchHitBackground,
      searchHitBackgroundCurrent: base.searchHitBackgroundCurrent,
      searchHitForeground: base.searchHitForeground,
    );
  }
}
