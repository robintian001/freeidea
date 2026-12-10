// 工作台主题 token（单一真源）。
//
// 约定（见 AGENTS.md）：组件里禁止出现 `Color(0xFF...)` 十六进制字面量，
// 一律引用这里的语义 token；间距/字号走 token。做 light/dark 切换或换主题时，
// 只需改本文件。
//
// 色板对齐 IntelliJ IDEA「New UI」默认深色主题（2024/2025）：
// 极深窗口底 + 冷灰面板 + 品牌蓝强调 + 圆角紧凑 chrome。
import 'package:flutter/material.dart';

/// 语义颜色 token。命名按用途而非色值，避免"红色按钮"式误用。
class IdeColors {
  const IdeColors._();

  /// 编辑器 / 窗口背景（最深，New UI #1E1F22）。
  static const Color background = Color(0xFF1E1F22);

  /// 工具窗口 / 左右侧栏背景（New UI #26282B）。
  static const Color panel = Color(0xFF26282B);

  /// 次级头部：菜单栏 / 工具栏 / Tab 条 / 状态栏 / 面包屑底（New UI #2B2D30）。
  static const Color header = Color(0xFF2B2D30);

  /// 输入框 / 悬停块 / 控件底（New UI #393B40）。
  static const Color controls = Color(0xFF393B40);

  /// 区域分隔边框（New UI #4B4E52）。
  static const Color border = Color(0xFF4B4E52);

  /// 更弱的内部分隔线（New UI #393B3D）。
  static const Color borderSubtle = Color(0xFF393B3D);

  /// 强调色 / primary（New UI 品牌蓝 #3574F0）。
  static const Color accent = Color(0xFF3574F0);

  /// 强调色悬停 / 链接（New UI #4D8EF7）。
  static const Color accentHover = Color(0xFF4D8EF7);

  /// 列表 / 树选中行背景（New UI 聚焦选中蓝 #2C4A78）。
  static const Color selection = Color(0xFF2C4A78);

  /// 非聚焦选中行背景。
  static const Color selectionInactive = Color(0xFF3A3D41);

  /// 文件夹图标色（New UI 已去黄，改冷灰蓝 #7CA0CF）。
  static const Color folder = Color(0xFF7CA0CF);

  /// 编辑器当前行高亮底（New UI 深色下极淡提亮）。
  static const Color currentLine = Color(0xFF26282E);

  /// 编辑器行号（非活动行）色。
  static const Color gutter = Color(0xFF606366);

  /// 编辑器当前行行号 / 强调前景色。
  static const Color gutterActive = Color(0xFFA9ACB1);

  // 文本色：New UI 近白前景 + 分级灰阶。
  static const Color textPrimary = Color(0xFFDFE1E5);
  static const Color textSecondary = Color(0xFFA9ACB1);
  static const Color textMuted = Color(0xFF7A7E85);
  static const Color textFaint = Color(0xFF565A5F);
  static const Color textOnSelection = Color(0xFFFFFFFF);
}

/// 字体 token。
///
/// [editor] 族名与 `pubspec.yaml` 的 `fonts:` 注册一致；在你把 JetBrains Mono
/// TTF 放入 `fonts/` 并注册前，Flutter 会静默回落到系统等宽字体（优雅降级）。
class IdeFonts {
  const IdeFonts._();

  /// 编辑器 / 终端等宽字体族。
  static const String editor = 'JetBrainsMono';

  /// UI 界面字体族；null 表示用系统默认无衬线（New UI 原生用 Inter，可后续内嵌）。
  static const String? ui = null;

  /// 编辑器字号与行高倍数（New UI 默认 13 / ~1.3）。
  static const double editorSize = 13;
  static const double editorLineHeight = 1.3;

  /// 界面基础字号。
  static const double uiSize = 13;
}

/// 间距与条高 token（尽量贴近 New UI 紧凑度量）。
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
  static const double toolbarHeight = 40;
  static const double toolWindowHeaderHeight = 30;
  static const double tabBarHeight = 36;
  static const double statusBarHeight = 24;

  // New UI 专属度量。
  static const double stripeWidth = 40; // 左/右工具窗口条宽
  static const double treeRowHeight = 24; // 文件树定高行
  static const double treeIndent = 16; // 每层缩进
  static const double tabRadius = 8; // Tab 顶部圆角
}

/// 应用深色主题（New UI Dark）。[FreeideaApp] 与 widget 测试共用。
ThemeData freeideaDarkTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: IdeColors.background,
    dividerColor: IdeColors.borderSubtle,
    colorScheme: const ColorScheme.dark(
      primary: IdeColors.accent,
      secondary: IdeColors.accentHover,
      surface: IdeColors.background,
      onSurface: IdeColors.textPrimary,
      onPrimary: IdeColors.textOnSelection,
    ),
  );
  return base.copyWith(
    // New UI 下拉菜单：panel 底、圆角、紧凑行高。
    popupMenuTheme: PopupMenuThemeData(
      color: IdeColors.header,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: const BorderSide(color: IdeColors.border),
      ),
      textStyle: const TextStyle(
        fontSize: IdeFonts.uiSize,
        color: IdeColors.textPrimary,
      ),
    ),
    // New UI 细滚动条。
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(IdeColors.border.withValues(alpha: 0.6)),
      trackColor: const WidgetStatePropertyAll(Colors.transparent),
      radius: const Radius.circular(6),
      thickness: WidgetStatePropertyAll(8),
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: const BoxDecoration(color: IdeColors.controls),
      textStyle: const TextStyle(
        fontSize: 12,
        color: IdeColors.textPrimary,
      ),
    ),
  );
}
