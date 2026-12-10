// 编辑器 / 外观的设置态（M2.5 体验打磨）。
//
// [editorFontSizeProvider] 真正驱动编辑器（改后即时重建 CodeEditorStyle）；
// [themeModeProvider] 驱动全局 light/dark 切换（在 FreeideaApp 接线）。设置不写盘，
// 重启回落默认。采用最简单的 StateProvider：设置只在运行时生效。
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';

/// 编辑器字号（逻辑像素）。默认取主题 token [IdeFonts.editorSize]。
final editorFontSizeProvider =
    StateProvider<double>((_) => IdeFonts.editorSize);

/// 主题模式（dark / light / system）。默认深色，对齐 New UI 默认观感。
final themeModeProvider = StateProvider<ThemeMode>((_) => ThemeMode.dark);

/// 字号可调区间（供 Settings 对话框夹取）。
const double kEditorFontSizeMin = 8;
const double kEditorFontSizeMax = 32;
