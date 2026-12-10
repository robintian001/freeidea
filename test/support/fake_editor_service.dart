// 测试用的假 EditorService：绕开 Rust FFI，用内存 Map 模拟 buffer。
//
// 供 widget / provider 测试通过 editorServiceProvider.overrideWithValue 注入。
// edit 采用最简 UTF-16 (line,col)→offset 应用，够覆盖脏标记与内容一致性断言。
import 'package:freeidea/services/editor_service.dart';

class FakeEditorService extends EditorService {
  /// path → 初始文本。
  final Map<String, String> files;

  final Map<int, String> _docs = {};
  final Map<int, bool> _dirty = {};
  final List<int> opened = [];
  final List<int> closed = [];
  final List<int> saved = [];

  int _next = 1;

  FakeEditorService(this.files);

  @override
  int open(String path) {
    final id = _next++;
    _docs[id] = files[path] ?? '';
    _dirty[id] = false;
    opened.add(id);
    return id;
  }

  @override
  void close(int id) {
    closed.add(id);
    _docs.remove(id);
    _dirty.remove(id);
  }

  @override
  String getText(int id) => _docs[id] ?? '';

  @override
  bool isDirty(int id) => _dirty[id] ?? false;

  @override
  int lineCount(int id) =>
      RegExp(r'\n').allMatches(getText(id)).length + 1;

  @override
  String pathOf(int id) => files.keys.firstWhere(
        (p) => _docs.containsKey(id),
        orElse: () => '',
      );

  @override
  BufferEditMeta edit(int id, EditRange r, String newText) {
    final doc = _docs[id] ?? '';
    final start = _posToOffset(doc, r.startLine, r.startCol);
    final end = _posToOffset(doc, r.endLine, r.endCol);
    final lo = start < end ? start : end;
    final hi = start < end ? end : start;
    _docs[id] = doc.substring(0, lo) + newText + doc.substring(hi);
    _dirty[id] = true;
    return BufferEditMeta(
      startLine: r.startLine,
      startCol: r.startCol,
      oldEndLine: r.endLine,
      oldEndCol: r.endCol,
      newText: newText,
      newEndLine: r.endLine,
      newEndCol: r.endCol,
      dirty: true,
      canUndo: true,
      canRedo: false,
    );
  }

  @override
  void markSaved(int id) {
    saved.add(id);
    _dirty[id] = false;
  }

  @override
  BufferEditMeta? undo(int id) => null;

  @override
  BufferEditMeta? redo(int id) => null;

  static int _posToOffset(String text, int line, int col) {
    var curLine = 0;
    var i = 0;
    while (curLine < line && i < text.length) {
      if (text.codeUnitAt(i) == 0x0A) curLine++;
      i++;
    }
    return i + col;
  }
}
