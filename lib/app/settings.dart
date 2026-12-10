// 编辑器 / 外观的设置态（M2.5 体验打磨）。
//
// 目前仅 [editorFontSizeProvider] 真正驱动编辑器（改后即时重建 CodeEditorStyle）；
// 主题（light）与各下拉的持久化留待后续（light token + 配置文件写入）。
// 采用最简单的 StateProvider：设置只在运行时生效，不写盘。
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';

/// 编辑器字号（逻辑像素）。默认取主题 token [IdeFonts.editorSize]。
final editorFontSizeProvider =
    StateProvider<double>((_) => IdeFonts.editorSize);

/// 字号可调区间（供 Settings 对话框夹取）。
const double kEditorFontSizeMin = 8;
const double kEditorFontSizeMax = 32;
