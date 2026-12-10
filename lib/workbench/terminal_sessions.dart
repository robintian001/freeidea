// 多终端会话模型（M3 收尾）。
//
// 每个会话持有：xterm 核心模型 Terminal（前端无关）+ Rust PTY 会话 id + 输出订阅。
// 关键：生命周期放在 provider（NotifierProvider，非 autoDispose）而非 widget State，
// 使 shell 在「切换 Tab / 折叠终端面板」时依旧存活、后台输出继续累积（订阅独立于视图）。
// widget 层只负责把某个会话的 Terminal 模型接到 TerminalView 上，视图可随意重挂。
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart';

import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/terminal_service.dart';

/// 单个终端会话（一个 PTY ↔ 一个 xterm [Terminal] 模型）。
class TerminalSession {
  TerminalSession({
    required this.key,
    required this.title,
    required this.id,
    required this.service,
  }) {
    // 输入 / resize 直接接回 PTY；订阅输出喂给模型（与是否有视图挂载无关）。
    model.onOutput = _onOutput;
    model.onResize = _onResize;
    _sub = service
        .output(id)
        .cast<List<int>>()
        .transform(const Utf8Decoder())
        .listen(
      model.write,
      onError: (Object e) => model.write('\n[terminal error] $e\n'),
    );
  }

  /// 稳定 Tab key（自增，永不复用）。
  final int key;

  /// Rust PTY 会话 id。
  final int id;

  final TerminalService service;

  /// Tab 标题（初始 "Terminal N"，日后可随 shell 的 cwd / 命令更新）。
  String title;

  /// xterm 核心模型；即使无 TerminalView 挂载也可累积输出。
  final Terminal model = Terminal(maxLines: 10000);

  StreamSubscription<String>? _sub;

  void _onOutput(String data) {
    try {
      service.write(id, utf8.encode(data));
    } catch (_) {
      // 写失败不应打断终端交互（会话可能已随进程结束）。
    }
  }

  void _onResize(int cols, int rows, int pixelWidth, int pixelHeight) {
    if (rows <= 0 || cols <= 0) return;
    try {
      service.resize(id, rows, cols);
    } catch (_) {
      // 同上，忽略。
    }
  }

  /// 结束会话：取消订阅 + kill PTY。
  void dispose() {
    _sub?.cancel();
    _sub = null;
    model.onOutput = null;
    model.onResize = null;
    try {
      service.kill(id);
    } catch (_) {
      // 关闭失败无需打扰。
    }
  }
}

/// 会话集合 + 当前激活 key（null 表示无）。
class TerminalSessionsState {
  final List<TerminalSession> sessions;
  final int? activeKey;

  const TerminalSessionsState({this.sessions = const [], this.activeKey});

  TerminalSession? get active {
    if (activeKey == null) return null;
    for (final s in sessions) {
      if (s.key == activeKey) return s;
    }
    return null;
  }

  /// 激活项在列表中的下标；无激活时为 -1。
  int get activeIndex => sessions.indexWhere((s) => s.key == activeKey);

  bool get isEmpty => sessions.isEmpty;
}

class TerminalSessionsNotifier extends Notifier<TerminalSessionsState> {
  int _nextKey = 1;

  @override
  TerminalSessionsState build() {
    // 容器销毁（应用退出）时回收所有仍在运行的 shell。
    ref.onDispose(() {
      for (final s in state.sessions) {
        s.dispose();
      }
    });
    return const TerminalSessionsState();
  }

  /// 新建一个 shell 会话并激活；起不来（受限环境无 PTY）则静默跳过。
  void newSession() {
    final service = ref.read(terminalServiceProvider);
    final cwd = ref.read(projectRootProvider);
    final int id;
    try {
      // 初始尺寸占位；首个 TerminalView 布局后会经 onResize 回传真实行列。
      id = service.start(cwd: cwd, rows: 24, cols: 80);
    } on TerminalException {
      return;
    }
    final key = _nextKey++;
    final session = TerminalSession(
      key: key,
      title: 'Terminal $key',
      id: id,
      service: service,
    );
    state = TerminalSessionsState(
      sessions: [...state.sessions, session],
      activeKey: key,
    );
  }

  void setActive(int key) {
    if (state.activeKey == key) return;
    if (!state.sessions.any((s) => s.key == key)) return;
    state = TerminalSessionsState(
      sessions: state.sessions,
      activeKey: key,
    );
  }

  /// 关闭指定会话（kill PTY）；若为激活项则相邻会话接管激活。
  void closeSession(int key) {
    final idx = state.sessions.indexWhere((s) => s.key == key);
    if (idx < 0) return;
    state.sessions[idx].dispose();
    final sessions = [...state.sessions]..removeAt(idx);
    int? active = state.activeKey;
    if (active == key) {
      if (sessions.isEmpty) {
        active = null;
      } else {
        active = sessions[idx < sessions.length ? idx : sessions.length - 1].key;
      }
    }
    state = TerminalSessionsState(sessions: sessions, activeKey: active);
  }

  /// 关闭全部会话（回收所有 PTY）。
  void closeAll() {
    for (final s in state.sessions) {
      s.dispose();
    }
    state = const TerminalSessionsState();
  }
}

final terminalSessionsProvider =
    NotifierProvider<TerminalSessionsNotifier, TerminalSessionsState>(
        TerminalSessionsNotifier.new);
