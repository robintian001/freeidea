// 测试用的假 PsiService：绕开 Rust FFI，返回预设的 span 列表。
//
// 供 widget 测试通过 psiServiceProvider.overrideWithValue 注入；默认无着色，
// 需要断言上色时把 highlight 结果替换为具体 span 即可。
import 'package:freeidea/services/psi_service.dart';

class FakePsiService extends PsiService {
  /// bufferId → spans；未列出的 id 返回空列表（等价于"不着色"）。
  final Map<int, List<HighlightSpan>> spans;

  /// bufferId → symbols；未列出的 id 返回空列表（等价于"无符号"）。
  final Map<int, List<Symbol>> symbolMap;

  /// 记录每个 bufferId 被拉取高亮的次数，便于断言"编辑后触发重刷"。
  final List<int> requested = [];

  FakePsiService({this.spans = const {}, this.symbolMap = const {}});

  @override
  List<HighlightSpan> highlight(int bufferId) {
    requested.add(bufferId);
    return spans[bufferId] ?? const [];
  }

  @override
  List<Symbol> symbols(int bufferId) {
    requested.add(bufferId);
    return symbolMap[bufferId] ?? const [];
  }

  @override
  String? languageFor(String extension) {
    switch (extension) {
      case 'rs':
        return 'rust';
      case 'dart':
        return 'dart';
      default:
        return null;
    }
  }
}
