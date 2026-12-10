// 最小文本 diff → UTF-16 (line,col) 编辑范围（M2 step-3）。
//
// 用途：编辑器把 re_editor 控制器的一次变更（preValue.text → value.text）折算成
// Rust buffer 的 `[start,end) 替换为 inserted`，从而单向回写缓冲。
//
// 坐标语义与 Rust 侧完全一致：**UTF-16 code unit**（Dart String 的索引本就是
// UTF-16，故列 = offset - 行首 offset 天然对齐）。公共前缀/后缀法只保证「最小」，
// 关键是把边界回退到码点边界，绝不把代理对（非 BMP）从中间切开。

/// 一次最小编辑：把旧文档 `[startLine,startCol)-(endLine,endCol)` 替换为 [inserted]。
class TextDelta {
  final int startLine;
  final int startCol;
  final int endLine;
  final int endCol;

  /// 插入的文本（UTF-16 完整码点）；空串表示纯删除。
  final String inserted;

  const TextDelta(
    this.startLine,
    this.startCol,
    this.endLine,
    this.endCol,
    this.inserted,
  );

  bool get isNoop =>
      inserted.isEmpty && startLine == endLine && startCol == endCol;

  @override
  String toString() =>
      'TextDelta($startLine:$startCol-$endLine:$endCol, +"$inserted")';
}

class TextDiff {
  const TextDiff._();

  /// 计算 [oldText] → [newText] 的最小 UTF-16 编辑。
  static TextDelta compute(String oldText, String newText) {
    if (oldText == newText) {
      return const TextDelta(0, 0, 0, 0, '');
    }

    final oldLen = oldText.length;
    final newLen = newText.length;

    // 公共前缀（按 UTF-16 单元）。
    int prefix = 0;
    final maxPrefix = oldLen < newLen ? oldLen : newLen;
    while (prefix < maxPrefix &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }
    // 回退到码点边界：边界处若指向低代理则前移一位（其高代理在左侧已配对的字符要并入变更区）。
    while (prefix > 0 &&
        (_splitsPair(oldText, prefix) || _splitsPair(newText, prefix))) {
      prefix--;
    }

    // 公共后缀（按 UTF-16 单元），不超过前缀剩余。
    int suffix = 0;
    final maxSuffix = (oldLen - prefix) < (newLen - prefix)
        ? (oldLen - prefix)
        : (newLen - prefix);
    while (suffix < maxSuffix &&
        oldText.codeUnitAt(oldLen - 1 - suffix) ==
            newText.codeUnitAt(newLen - 1 - suffix)) {
      suffix++;
    }
    while (suffix > 0 &&
        (_splitsPair(oldText, oldLen - suffix) ||
            _splitsPair(newText, newLen - suffix))) {
      suffix--;
    }

    final oldEnd = oldLen - suffix;
    final newEnd = newLen - suffix;
    final inserted = newText.substring(prefix, newEnd);
    final start = _offsetToPos(oldText, prefix);
    final end = _offsetToPos(oldText, oldEnd);
    return TextDelta(start.$1, start.$2, end.$1, end.$2, inserted);
  }

  /// 索引 [i] 是否指向一个低代理（即该处会拆开一个代理对）。
  static bool _splitsPair(String s, int i) {
    if (i <= 0 || i >= s.length) return false;
    final cu = s.codeUnitAt(i);
    return cu >= 0xDC00 && cu <= 0xDFFF;
  }

  /// UTF-16 全局 offset → (line, col)（0-based 行，UTF-16 列）。
  static (int, int) _offsetToPos(String text, int offset) {
    var line = 0;
    var lineStart = 0;
    for (var i = 0; i < offset; i++) {
      if (text.codeUnitAt(i) == 0x0A /* \n */) {
        line++;
        lineStart = i + 1;
      }
    }
    return (line, offset - lineStart);
  }
}
