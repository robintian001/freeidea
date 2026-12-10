// buildHighlightSpan 的纯算法单测（M4-3）。
//
// 不挂 CodeEditorWidget / 不调 FFI，直接喂入 spans + lineText，核对
// 分段文本与颜色。避开 re_editor 内部 cursor Timer.periodic 在
// flutter_test 结束时误报 pending timers 的问题。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/services/psi_service.dart';

/// 深度遍历 TextSpan 树，按 leaf 顺序收集 (text, color)。
List<(String, Color?)> _flatten(InlineSpan root) {
  final out = <(String, Color?)>[];
  void walk(InlineSpan s) {
    if (s is TextSpan) {
      if (s.text != null && s.text!.isNotEmpty) {
        out.add((s.text!, s.style?.color));
      }
      for (final c in s.children ?? const <InlineSpan>[]) {
        walk(c);
      }
    }
  }

  walk(root);
  return out;
}

const TextStyle _base = TextStyle(color: Color(0xFFDFE1E5));

Color _color(HighlightKind k) {
  final ide = IdePalette.dark;
  return switch (k) {
    HighlightKind.comment => ide.syntaxComment,
    HighlightKind.string => ide.syntaxString,
    HighlightKind.number => ide.syntaxNumber,
    HighlightKind.keyword => ide.syntaxKeyword,
    HighlightKind.type => ide.syntaxType,
    HighlightKind.function => ide.syntaxFunction,
    HighlightKind.variable => ide.syntaxVariable,
    HighlightKind.constant => ide.syntaxConstant,
    HighlightKind.operator_ => ide.syntaxOperator,
    HighlightKind.punctuation => ide.syntaxPunctuation,
  };
}

void main() {
  test('empty spans falls through to fallback', () {
    final fb = const TextSpan(text: 'hi', style: _base);
    final out = buildHighlightSpan(
      lineStartUtf16: 0,
      lineText: 'hi',
      spans: const [],
      baseStyle: _base,
      colorFor: _color,
      fallback: fb,
    );
    expect(out, same(fb));
  });

  test('empty line falls through to fallback', () {
    final fb = const TextSpan(text: '', style: _base);
    final out = buildHighlightSpan(
      lineStartUtf16: 0,
      lineText: '',
      spans: const [
        HighlightSpan(start: 0, end: 5, kind: HighlightKind.keyword),
      ],
      baseStyle: _base,
      colorFor: _color,
      fallback: fb,
    );
    expect(out, same(fb));
  });

  test('keyword span paints matching range; other chars keep base', () {
    const text = 'fn main() {}';
    final out = buildHighlightSpan(
      lineStartUtf16: 0,
      lineText: text,
      spans: const [
        HighlightSpan(start: 0, end: 2, kind: HighlightKind.keyword),
      ],
      baseStyle: _base,
      colorFor: _color,
    );
    final leaves = _flatten(out);
    final fn = leaves.firstWhere((l) => l.$1 == 'fn');
    expect(fn.$2, IdePalette.dark.syntaxKeyword);
    // 后续未着色段应回到 _base.color。
    final rest = leaves.firstWhere((l) => l.$1.contains('main'));
    expect(rest.$2, _base.color);
  });

  test('narrow span overrides wide span on overlapping range', () {
    const text = 'let x = 1;';
    // 宽 0..10 keyword；窄 4..5 function。Rust 侧保证窄者排后，
    // 这里手工传同序 → 期望 [4,5) 'x' 显示 function 色，其余保持 keyword。
    final out = buildHighlightSpan(
      lineStartUtf16: 0,
      lineText: text,
      spans: const [
        HighlightSpan(start: 0, end: 10, kind: HighlightKind.keyword),
        HighlightSpan(start: 4, end: 5, kind: HighlightKind.function),
      ],
      baseStyle: _base,
      colorFor: _color,
    );
    final leaves = _flatten(out);
    final x = leaves.firstWhere((l) => l.$1 == 'x');
    expect(x.$2, IdePalette.dark.syntaxFunction);
    final let = leaves.firstWhere((l) => l.$1 == 'let ');
    expect(let.$2, IdePalette.dark.syntaxKeyword);
  });

  test('span starting on previous line clips to line head', () {
    // lineStartUtf16=4，lineText='def'; span 覆盖全局 [2..6) → 本行应取 [0..2)。
    final out = buildHighlightSpan(
      lineStartUtf16: 4,
      lineText: 'def',
      spans: const [
        HighlightSpan(start: 2, end: 6, kind: HighlightKind.string),
      ],
      baseStyle: _base,
      colorFor: _color,
    );
    final leaves = _flatten(out);
    final de = leaves.firstWhere((l) => l.$1 == 'de');
    expect(de.$2, IdePalette.dark.syntaxString);
    final f = leaves.firstWhere((l) => l.$1 == 'f');
    expect(f.$2, _base.color);
  });

  test('span entirely before line is skipped', () {
    final out = buildHighlightSpan(
      lineStartUtf16: 100,
      lineText: 'abc',
      spans: const [
        HighlightSpan(start: 0, end: 50, kind: HighlightKind.comment),
        HighlightSpan(start: 100, end: 103, kind: HighlightKind.number),
      ],
      baseStyle: _base,
      colorFor: _color,
    );
    final leaves = _flatten(out);
    final abc = leaves.firstWhere((l) => l.$1 == 'abc');
    expect(abc.$2, IdePalette.dark.syntaxNumber);
  });
}
