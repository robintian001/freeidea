// Rust api::fs 的 Dart 侧薄包装。
//
// - 把 frb 抛出的原始异常统一转为 [FsException]
// - 未来在这里加缓存 / 重试 / 路径规范化 / 事件订阅
// - 消费方通过 [fsServiceProvider] 拿到实例，方便测试覆盖
//
// 命名说明：类内方法故意与 frb 顶层函数不同名（readDir / exists / readHead），
// 避免在方法体内调用同名 frb 函数时被解析成自身递归。
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/src/rust/api/fs.dart';

export 'package:freeidea/src/rust/api/fs.dart' show FileNode;

/// fs 层统一异常。UI 捕获后可展示到 SnackBar / 状态栏。
class FsException implements Exception {
  final String message;
  const FsException(this.message);

  @override
  String toString() => 'FsException: $message';
}

class FsService {
  const FsService();

  /// 读取目录第一层子项（懒加载）。参见 Rust 侧 `api::fs::read_dir_once`。
  List<FileNode> readDir(String path) {
    try {
      return readDirOnce(path: path);
    } catch (e) {
      throw FsException('readDirOnce($path) failed: $e');
    }
  }

  bool exists(String path) {
    try {
      return fileExists(path: path);
    } catch (e) {
      throw FsException('fileExists($path) failed: $e');
    }
  }

  /// 读取文本前 [maxBytes] 字节；M2 编辑器 preview / peek 使用。
  String readHead(String path, {int maxBytes = 4096}) {
    try {
      return readTextHead(path: path, maxBytes: maxBytes);
    } catch (e) {
      throw FsException('readTextHead($path) failed: $e');
    }
  }

  /// 覆盖写入文本文件（不存在则创建，父目录自动建）；M2 编辑器保存使用。
  void write(String path, String content) {
    try {
      writeText(path: path, content: content);
    } catch (e) {
      throw FsException('writeText($path) failed: $e');
    }
  }

  /// 新建空文件（已存在则抛 [FsException]）；项目视图 New File 使用。
  void newFile(String path) {
    try {
      createFile(path: path);
    } catch (e) {
      throw FsException('createFile($path) failed: $e');
    }
  }

  /// 新建单层目录（已存在则抛 [FsException]）；项目视图 New Folder 使用。
  void newDir(String path) {
    try {
      createDir(path: path);
    } catch (e) {
      throw FsException('createDir($path) failed: $e');
    }
  }

  /// 删除文件或目录（目录递归）；项目视图 Delete 使用。
  void delete(String path) {
    try {
      deletePath(path: path);
    } catch (e) {
      throw FsException('deletePath($path) failed: $e');
    }
  }

  /// 重命名 / 移动（目标已存在则抛 [FsException]）；项目视图 Rename 使用。
  void rename(String from, String to) {
    try {
      renamePath(from: from, to: to);
    } catch (e) {
      throw FsException('renamePath($from -> $to) failed: $e');
    }
  }
}

final fsServiceProvider = Provider<FsService>((ref) => const FsService());
