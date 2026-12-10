// TextDiff 单元测试：核心不变量是把 delta 应用回旧文本必须还原出新文本。
import 'package:flutter_test/flutter_test.dart';
import 'package:freeidea/editor/text_diff.dart';

/// 用 UTF-16 (line,col) 把 delta 应用回 [old]，用于校验 compute 的正确性。
/// 与 Rust buffer 的 edit 语义等价（[start,end) 替换为 inserted）。
String applyDelta(String old, TextDelta d) {
  final start = _posToOffset(old, d.startLine, d.startCol);
  final end = _posToOffset(old, d.endLine, d.endCol);
  return old.substring(0, start) + d.inserted + old.substring(end);
}

int _posToOffset(String text, int line, int col) {
  var curLine = 0;
  var i = 0;
  while (curLine < line && i < text.length) {
    if (text.codeUnitAt(i) == 0x0A) curLine++;
    i++;
  }
  // i 现在是第 line 行行首的 UTF-16 offset。
  return i + col;
}

void main() {
  TextDelta delta(String a, String b) => TextDiff.compute(a, b);

  test('noop on identical', () {
    final d = delta('hello', 'hello');
    expect(d.isNoop, isTrue);
    expect(applyDelta('hello', d), 'hello');
  });

  test('pure insert at end', () {
    final d = delta('ab', 'abc');
    expect(d.isNoop, isFalse);
    expect(d.inserted, 'c');
    expect([d.startLine, d.startCol, d.endLine, d.endCol], [0, 2, 0, 2]);
    expect(applyDelta('ab', d), 'abc');
  });

  test('pure insert at front', () {
    final d = delta('bc', 'abc');
    expect(d.inserted, 'a');
    expect([d.startCol, d.endCol], [0, 0]);
    expect(applyDelta('bc', d), 'abc');
  });

  test('delete middle', () {
    final d = delta('abcdef', 'abef');
    expect(d.inserted, '');
    expect([d.startLine, d.startCol, d.endLine, d.endCol], [0, 2, 0, 4]);
    expect(applyDelta('abcdef', d), 'abef');
  });

  test('replace word', () {
    final d = delta('hello world', 'hello rust');
    expect(d.inserted, 'rust');
    expect([d.startCol, d.endCol], [6, 11]);
    expect(applyDelta('hello world', d), 'hello rust');
  });

  test('multi-line insert newline', () {
    final d = delta('a\nb', 'a\nX\nb');
    expect(applyDelta('a\nb', d), 'a\nX\nb');
    // 变更落在第一行末尾之后。
    expect(d.startLine, 1);
  });

  test('delete whole line across newlines', () {
    const old = 'l1\nl2\nl3';
    const neu = 'l1\nl3';
    final d = delta(old, neu);
    expect(applyDelta(old, d), neu);
  });

  test('surrogate pair replaced does not split', () {
    // 😀 (D83D DE00) → 😁 (D83D DE01)：边界须回退到码点起始。
    const old = 'x😀y';
    const neu = 'x😁y';
    final d = delta(old, neu);
    // 起点列不应落在代理对中间（不能是拆分位）。
    final off = _posToOffset(old, d.startLine, d.startCol);
    expect(off, 1); // 指向 emoji 高代理起始
    expect(applyDelta(old, d), neu);
  });

  test('insert emoji', () {
    final d = delta('ab', 'a😀b');
    expect(d.inserted, '😀');
    expect(applyDelta('ab', d), 'a😀b');
  });

  test('delete emoji', () {
    final d = delta('a😀b', 'ab');
    expect(applyDelta('a😀b', d), 'ab');
  });

  test('emoji column is utf16', () {
    // 在 emoji 之后插入字符，起点列应为 3（a=1 + 😀=2）。
    final d = delta('a😀', 'a😀b');
    expect(d.startCol, 3);
    expect(applyDelta('a😀', d), 'a😀b');
  });

  test('fuzz: applyDelta reconstructs newText', () {
    final cases = <(String, String)>[
      ('', 'a'),
      ('a', ''),
      ('foo bar baz', 'foo BAR baz'),
      ('line1\nline2\nline3', 'line1\nline2 changed\nline3'),
      ('🚀 launch', '🚀 launching'),
      ('abc', 'abd'),
      ('a\nb\nc', 'a\nb\nc\n'),
      ('\n\n', '\n\n\n'),
      ('日本語テキスト', '日本語テスト'), // 全是 BMP，1 utf16/char
    ];
    for (final (a, b) in cases) {
      final d = delta(a, b);
      expect(applyDelta(a, d), b, reason: 'delta($a -> $b) = $d');
    }
  });
}
