// Rust api::psi 的 Dart 侧薄包装（M4-3）。
//
// 与 editor_service 同套：把 frb 抛出的原始异常转成 [PsiException]，消费方通过
// [psiServiceProvider] 拿实例；测试可 override 该 provider 提供假 span，绕开 Rust。
//
// 命名与 frb 顶层函数（highlightBuffer / detectLanguage）刻意区分，避免方法体内
// 同名调用被解析成自身递归。
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/src/rust/api/psi.dart' as psi;

export 'package:freeidea/src/rust/api/psi.dart'
    show HighlightKind, HighlightSpan, Symbol, SymbolKind;

/// PSI 层统一异常。UI 侧着色失败可静默降级（当无 span 处理）。
class PsiException implements Exception {
  final String message;
  const PsiException(this.message);

  @override
  String toString() => 'PsiException: $message';
}

class PsiService {
  const PsiService();

  /// 对已打开的 buffer 产高亮 span 列表（UTF-16 code unit 偏移）。
  /// 未知扩展名返回空列表；buffer 失效或 Rust 侧报错时抛 [PsiException]。
  List<psi.HighlightSpan> highlight(int bufferId) {
    try {
      return psi.highlightBuffer(bufferId: bufferId);
    } catch (e) {
      throw PsiException('highlightBuffer($bufferId) failed: $e');
    }
  }

  /// 扩展名 → 语言标识（"rust"/"dart"），未识别返回 null。
  String? languageFor(String extension) {
    try {
      return psi.detectLanguage(extension_: extension);
    } catch (e) {
      throw PsiException('detectLanguage($extension) failed: $e');
    }
  }

  /// 对已打开的 buffer 产符号定义列表（行升序）。未知扩展名返回空列表；
  /// buffer 失效或 Rust 侧报错时抛 [PsiException]。
  List<psi.Symbol> symbols(int bufferId) {
    try {
      return psi.findSymbols(bufferId: bufferId);
    } catch (e) {
      throw PsiException('findSymbols($bufferId) failed: $e');
    }
  }
}

final psiServiceProvider = Provider<PsiService>((ref) => const PsiService());
