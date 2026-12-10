// 测试用的假 FsService：绕开 Rust FFI，用内存 Map 模拟磁盘。
//
// 供 provider / widget 测试通过 fsServiceProvider.overrideWithValue 注入。
// write 记录到 [writes]（按调用顺序）并落到内存，供保存链路断言。
import 'package:freeidea/services/fs_service.dart';

class FakeFsService extends FsService {
  /// path → 磁盘内容（初始可预置，write 会覆盖）。
  final Map<String, String> disk;

  /// 依次记录每次 write 的 (path, content)，断言写盘行为。
  final List<(String, String)> writes = [];

  FakeFsService([Map<String, String>? disk]) : disk = disk ?? {};

  @override
  void write(String path, String content) {
    writes.add((path, content));
    disk[path] = content;
  }

  @override
  bool exists(String path) => disk.containsKey(path);

  @override
  String readHead(String path, {int maxBytes = 4096}) {
    final c = disk[path] ?? '';
    return c.length <= maxBytes ? c : c.substring(0, maxBytes);
  }
}
