// Rust api::terminal 的 Dart 侧薄包装（M3 集成终端）。
//
// - 把 frb 原始异常统一转为 [TerminalException]
// - 输出流把 [api.TerminalChunk] 映射成 `Uint8List`，直接喂给 xterm.dart
// - 消费方通过 [terminalServiceProvider] 拿到实例，测试可 override 为假实现
//
// 命名说明：导入用 `as api` 前缀，方法名（start/write/...）与 frb 顶层函数
// （terminalStart/...）天然不同名，避免方法体内调用被解析成自身递归。
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/src/rust/api/terminal.dart' as api;

/// 终端层统一异常。UI 捕获后可展示到 SnackBar / 面板内提示。
class TerminalException implements Exception {
  final String message;
  const TerminalException(this.message);

  @override
  String toString() => 'TerminalException: $message';
}

class TerminalService {
  const TerminalService();

  /// 起一个 shell 会话，返回会话 id。[shell] 传空串则用 `$SHELL` / `/bin/sh`。
  int start({
    required String cwd,
    String shell = '',
    int rows = 24,
    int cols = 80,
  }) {
    try {
      return api
          .terminalStart(cwd: cwd, shell: shell, rows: rows, cols: cols)
          .toInt();
    } catch (e) {
      throw TerminalException('terminalStart($cwd) failed: $e');
    }
  }

  /// 把键盘输入原始字节写入 PTY。
  void write(int id, List<int> data) {
    try {
      api.terminalWrite(id: id, data: data);
    } catch (e) {
      throw TerminalException('terminalWrite($id) failed: $e');
    }
  }

  /// 随面板尺寸回传终端行列。
  void resize(int id, int rows, int cols) {
    try {
      api.terminalResize(id: id, rows: rows, cols: cols);
    } catch (e) {
      throw TerminalException('terminalResize($id) failed: $e');
    }
  }

  /// 结束会话并回收。
  void kill(int id) {
    try {
      api.terminalKill(id: id);
    } catch (e) {
      throw TerminalException('terminalKill($id) failed: $e');
    }
  }

  /// 订阅某会话的输出流（每会话仅一次），元素为 PTY 原始 ANSI 字节。
  Stream<Uint8List> output(int id) {
    try {
      return api.terminalOpenStream(id: id).map((chunk) => chunk.bytes);
    } catch (e) {
      throw TerminalException('terminalOpenStream($id) failed: $e');
    }
  }
}

final terminalServiceProvider =
    Provider<TerminalService>((ref) => const TerminalService());
