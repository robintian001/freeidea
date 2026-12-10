// Rust api::buffer 的 Dart 侧薄包装（M2 step-3）。
//
// 作用同 fs_service：把 frb 抛出的原始异常统一转成 [EditorException]，
// 消费方通过 [editorServiceProvider] 拿实例，测试用 fake 覆盖绕开 Rust FFI。
//
// 命名与 frb 顶层函数区（bufferOpen 等）不同（open/getText/...），避免方法体内
// 调用同名函数被解析成自身递归。坐标一律 UTF-16 (line,col)，与 Rust 侧契约一致。
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/src/rust/api/buffer.dart';

export 'package:freeidea/src/rust/api/buffer.dart' show BufferEditMeta;

/// buffer 层统一异常。UI 捕获后可展示到 SnackBar / 状态栏。
class EditorException implements Exception {
  final String message;
  const EditorException(this.message);

  @override
  String toString() => 'EditorException: $message';
}

/// 一次编辑的范围（UTF-16 坐标），闭区间起止由调用方保证 start<=end。
class EditRange {
  final int startLine;
  final int startCol;
  final int endLine;
  final int endCol;
  const EditRange(this.startLine, this.startCol, this.endLine, this.endCol);
}

class EditorService {
  const EditorService();

  /// 打开文件为缓冲，返回 BufferId（桌面端即 int）。
  int open(String path) {
    try {
      return bufferOpen(path: path).toInt();
    } catch (e) {
      throw EditorException('bufferOpen($path) failed: $e');
    }
  }

  void close(int id) {
    try {
      bufferClose(id: id);
    } catch (e) {
      throw EditorException('bufferClose($id) failed: $e');
    }
  }

  /// 读取整份文本（初次装载 / 小文件）。
  String getText(int id) {
    try {
      return bufferGetText(id: id);
    } catch (e) {
      throw EditorException('bufferGetText($id) failed: $e');
    }
  }

  String getRange(int id, EditRange range) {
    try {
      return bufferGetRange(
        id: id,
        startLine: range.startLine,
        startCol: range.startCol,
        endLine: range.endLine,
        endCol: range.endCol,
      );
    } catch (e) {
      throw EditorException('bufferGetRange($id) failed: $e');
    }
  }

  /// 用 [newText] 替换 [range]，返回编辑元信息（含 dirty / 可撤销标记）。
  BufferEditMeta edit(int id, EditRange range, String newText) {
    try {
      return bufferEdit(
        id: id,
        startLine: range.startLine,
        startCol: range.startCol,
        endLine: range.endLine,
        endCol: range.endCol,
        newText: newText,
      );
    } catch (e) {
      throw EditorException('bufferEdit($id) failed: $e');
    }
  }

  BufferEditMeta? undo(int id) {
    try {
      return bufferUndo(id: id);
    } catch (e) {
      throw EditorException('bufferUndo($id) failed: $e');
    }
  }

  BufferEditMeta? redo(int id) {
    try {
      return bufferRedo(id: id);
    } catch (e) {
      throw EditorException('bufferRedo($id) failed: $e');
    }
  }

  int lineCount(int id) {
    try {
      return bufferLineCount(id: id);
    } catch (e) {
      throw EditorException('bufferLineCount($id) failed: $e');
    }
  }

  bool isDirty(int id) {
    try {
      return bufferIsDirty(id: id);
    } catch (e) {
      throw EditorException('bufferIsDirty($id) failed: $e');
    }
  }

  void markSaved(int id) {
    try {
      bufferMarkSaved(id: id);
    } catch (e) {
      throw EditorException('bufferMarkSaved($id) failed: $e');
    }
  }

  String pathOf(int id) {
    try {
      return bufferPath(id: id);
    } catch (e) {
      throw EditorException('bufferPath($id) failed: $e');
    }
  }
}

final editorServiceProvider = Provider<EditorService>((ref) => const EditorService());
