// 测试替身：内存版 TerminalService，绕开 Rust PTY/FFI。
//
// 记录 start/write/resize/kill 调用，并为每个会话提供一个可控的输出流，
// 以便测试向终端「喂」字节并断言生命周期。
import 'dart:async';
import 'dart:typed_data';

import 'package:freeidea/services/terminal_service.dart';

class FakeTerminalService extends TerminalService {
  final List<String> startedCwds = [];
  final List<List<int>> written = [];
  final List<(int, int, int)> resized = [];
  final List<int> killed = [];

  int _nextId = 1;
  final Map<int, StreamController<Uint8List>> _streams = {};

  /// 最近一个会话的输出注入端（测试用它 `.add(bytes)` 模拟 shell 输出）。
  StreamController<Uint8List>? get lastController =>
      _streams.values.isEmpty ? null : _streams.values.last;

  @override
  int start({
    required String cwd,
    String shell = '',
    int rows = 24,
    int cols = 80,
  }) {
    startedCwds.add(cwd);
    final id = _nextId++;
    _streams[id] = StreamController<Uint8List>();
    return id;
  }

  @override
  void write(int id, List<int> data) => written.add(data);

  @override
  void resize(int id, int rows, int cols) => resized.add((id, rows, cols));

  @override
  void kill(int id) {
    killed.add(id);
    _streams.remove(id)?.close();
  }

  @override
  Stream<Uint8List> output(int id) => _streams[id]!.stream;
}
