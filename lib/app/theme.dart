// 工作台主题 token（单一真源）。
//
// 约定（见 AGENTS.md）：组件里禁止出现 `Color(0xFF...)` 十六进制字面量，
// 一律引用这里的语义 token；间距走 4px 网格。这样后续做 light/dark 切换或
// Settings 换主题时，只需改本文件（或再引一层 ThemeExtension）。
//
// 色板沿用 IDEA Darcula 深色基调：深背景 + 低对比灰 chrome + 单一冷色强调。
import 'package:flutter/material.dart';

/// 语义颜色 token。命名按用途而非色值，避免"红色按钮"式误用。
class IdeColors {
  const IdeColors._();

  /// 编辑器 / 主区背景（最深）。
  static const Color background = Color(0xFF2B2B2B);

  /// 面板 / 菜单栏 / 状态栏 / 工具栏背景，兼作 divider。
  static const Color panel = Color(0xFF3C3F41);

  /// 次级头部：工具窗口 header、Tab 栏、终端 header、面包屑条。
  static const Color header = Color(0xFF313335);

  /// 强调色 / primary（分隔条 hover、选中高亮描边）。
  static const Color accent = Color(0xFF4A88C7);

  /// 列表/树选中行背景。
  static const Color selection = Color(0xFF2F6BB3);

  /// 文件夹图标色。
  static const Color folder = Color(0xFFE8B339);

  // 文本色直接复用 Material 的 palette 常量即可（非 hex 字面量），
  // 这里仅收拢语义，便于未来统一调整。
  static const Color textPrimary = Colors.white70;
  static const Color textSecondary = Colors.white54;
  static const Color textMuted = Colors.white38;
  static const Color textFaint = Colors.white24;
  static const Color textOnSelection = Colors.white;
}

/// 间距 token（4px 网格）。
class IdeSpacing {
  const IdeSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;

  // 常用条高，集中定义避免各处散落的 magic number。
  static const double menuBarHeight = 30;
  static const double toolWindowHeaderHeight = 28;
  static const double tabBarHeight = 32;
  static const double statusBarHeight = 25;
}

/// 应用深色主题。[FreeideaApp] 与 widget 测试共用。
ThemeData freeideaDarkTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: IdeColors.background,
    dividerColor: IdeColors.panel,
    colorScheme: const ColorScheme.dark(
      primary: IdeColors.accent,
      surface: IdeColors.background,
    ),
  );
}
