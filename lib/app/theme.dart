// 工作台主题 token（单一真源）。
//
// 约定（见 AGENTS.md）：组件里禁止出现 `Color(0xFF...)` 十六进制字面量，
// 颜色一律走 `context.ide.xxx`（[IdePalette]，随 light/dark 切换），间距/字号走
// [IdeSpacing] / [IdeFonts] token。做 light/dark 切换或换主题时，只需改本文件。
//
// 色板对齐 IntelliJ IDEA「New UI」（2024/2025）：
// 深色为极深窗口底 + 冷灰面板 + 品牌蓝强调 + 圆角紧凑 chrome；浅色为初版近似值。
import 'package:flutter/material.dart';

/// 可切换的主题色板（ThemeExtension）——工作台颜色的单一真源。
///
/// 命名按用途而非色值，避免"红色按钮"式误用。提供 [IdePalette.dark]（New UI 深色）
/// 与 [IdePalette.light]（New UI 浅色初版，精确色值待 A 轨并排微调）。做 light/dark
/// 切换时组件从 `Theme.of(context)` 取当前色板，故不写死颜色常量。
///
/// 取用：`context.ide.textPrimary`（见 [IdePaletteContext]）。
@immutable
class IdePalette extends ThemeExtension<IdePalette> {
  const IdePalette({
    required this.background,
    required this.panel,
    required this.header,
    required this.controls,
    required this.border,
    required this.borderSubtle,
    required this.accent,
    required this.accentHover,
    required this.selection,
    required this.selectionInactive,
    required this.folder,
    required this.currentLine,
    required this.gutter,
    required this.gutterActive,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textFaint,
    required this.textOnSelection,
    required this.syntaxKeyword,
    required this.syntaxString,
    required this.syntaxNumber,
    required this.syntaxComment,
    required this.syntaxType,
    required this.syntaxFunction,
    required this.syntaxVariable,
    required this.syntaxConstant,
    required this.syntaxOperator,
    required this.syntaxPunctuation,
  });

  final Color background;
  final Color panel;
  final Color header;
  final Color controls;
  final Color border;
  final Color borderSubtle;
  final Color accent;
  final Color accentHover;
  final Color selection;
  final Color selectionInactive;
  final Color folder;
  final Color currentLine;
  final Color gutter;
  final Color gutterActive;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textFaint;
  final Color textOnSelection;

  // 语法高亮色系（M4-3）——与 crate::psi::HighlightKind 一一对应，
  // 深色参考 Darcula，浅色参考 JetBrains Light。
  final Color syntaxKeyword;
  final Color syntaxString;
  final Color syntaxNumber;
  final Color syntaxComment;
  final Color syntaxType;
  final Color syntaxFunction;
  final Color syntaxVariable;
  final Color syntaxConstant;
  final Color syntaxOperator;
  final Color syntaxPunctuation;

  /// New UI Dark——对齐 IDEA 默认深色主题。
  static const IdePalette dark = IdePalette(
    background: Color(0xFF1E1F22),
    panel: Color(0xFF26282B),
    header: Color(0xFF2B2D30),
    controls: Color(0xFF393B40),
    border: Color(0xFF4B4E52),
    borderSubtle: Color(0xFF393B3D),
    accent: Color(0xFF3574F0),
    accentHover: Color(0xFF4D8EF7),
    selection: Color(0xFF2C4A78),
    selectionInactive: Color(0xFF3A3D41),
    folder: Color(0xFF7CA0CF),
    currentLine: Color(0xFF26282E),
    gutter: Color(0xFF606366),
    gutterActive: Color(0xFFA9ACB1),
    textPrimary: Color(0xFFDFE1E5),
    textSecondary: Color(0xFFA9ACB1),
    textMuted: Color(0xFF7A7E85),
    textFaint: Color(0xFF565A5F),
    textOnSelection: Color(0xFFFFFFFF),
    // Darcula 对齐的语法色。
    syntaxKeyword: Color(0xFFCC7832),
    syntaxString: Color(0xFF6A8759),
    syntaxNumber: Color(0xFF6897BB),
    syntaxComment: Color(0xFF808080),
    syntaxType: Color(0xFFA9B7C6),
    syntaxFunction: Color(0xFFFFC66D),
    syntaxVariable: Color(0xFFA9B7C6),
    syntaxConstant: Color(0xFF9876AA),
    syntaxOperator: Color(0xFFA9B7C6),
    syntaxPunctuation: Color(0xFFA9B7C6),
  );

  /// New UI Light——初版近似值；精确色值属 A 轨（用户并排微调）范围。
  static const IdePalette light = IdePalette(
    background: Color(0xFFFFFFFF),
    panel: Color(0xFFF2F2F3),
    header: Color(0xFFE9ECF0),
    controls: Color(0xFFDDE0E4),
    border: Color(0xFFC4C4C4),
    borderSubtle: Color(0xFFE0E1E3),
    accent: Color(0xFF3574F0),
    accentHover: Color(0xFF4D8EF7),
    selection: Color(0xFFCCE0FF),
    selectionInactive: Color(0xFFE4E6EB),
    folder: Color(0xFF5B8DB8),
    currentLine: Color(0xFFF1F6FF),
    gutter: Color(0xFF999999),
    gutterActive: Color(0xFF6E6E6E),
    textPrimary: Color(0xFF26282B),
    textSecondary: Color(0xFF606060),
    textMuted: Color(0xFF808080),
    textFaint: Color(0xFFA6A6A6),
    textOnSelection: Color(0xFF000000),
    // JetBrains Light 对齐的语法色。
    syntaxKeyword: Color(0xFF0033B3),
    syntaxString: Color(0xFF067D06),
    syntaxNumber: Color(0xFF1750EB),
    syntaxComment: Color(0xFF8C8C8C),
    syntaxType: Color(0xFF6D737A),
    syntaxFunction: Color(0xFFFCB042),
    syntaxVariable: Color(0xFF7A7A7A),
    syntaxConstant: Color(0xFF0451A5),
    syntaxOperator: Color(0xFF000000),
    syntaxPunctuation: Color(0xFF000000),
  );

  @override
  IdePalette copyWith({
    Color? background,
    Color? panel,
    Color? header,
    Color? controls,
    Color? border,
    Color? borderSubtle,
    Color? accent,
    Color? accentHover,
    Color? selection,
    Color? selectionInactive,
    Color? folder,
    Color? currentLine,
    Color? gutter,
    Color? gutterActive,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textFaint,
    Color? textOnSelection,
    Color? syntaxKeyword,
    Color? syntaxString,
    Color? syntaxNumber,
    Color? syntaxComment,
    Color? syntaxType,
    Color? syntaxFunction,
    Color? syntaxVariable,
    Color? syntaxConstant,
    Color? syntaxOperator,
    Color? syntaxPunctuation,
  }) {
    return IdePalette(
      background: background ?? this.background,
      panel: panel ?? this.panel,
      header: header ?? this.header,
      controls: controls ?? this.controls,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      selection: selection ?? this.selection,
      selectionInactive: selectionInactive ?? this.selectionInactive,
      folder: folder ?? this.folder,
      currentLine: currentLine ?? this.currentLine,
      gutter: gutter ?? this.gutter,
      gutterActive: gutterActive ?? this.gutterActive,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textFaint: textFaint ?? this.textFaint,
      textOnSelection: textOnSelection ?? this.textOnSelection,
      syntaxKeyword: syntaxKeyword ?? this.syntaxKeyword,
      syntaxString: syntaxString ?? this.syntaxString,
      syntaxNumber: syntaxNumber ?? this.syntaxNumber,
      syntaxComment: syntaxComment ?? this.syntaxComment,
      syntaxType: syntaxType ?? this.syntaxType,
      syntaxFunction: syntaxFunction ?? this.syntaxFunction,
      syntaxVariable: syntaxVariable ?? this.syntaxVariable,
      syntaxConstant: syntaxConstant ?? this.syntaxConstant,
      syntaxOperator: syntaxOperator ?? this.syntaxOperator,
      syntaxPunctuation: syntaxPunctuation ?? this.syntaxPunctuation,
    );
  }

  @override
  IdePalette lerp(covariant IdePalette? other, double t) {
    if (other == null) return this;
    return IdePalette(
      background: Color.lerp(background, other.background, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      header: Color.lerp(header, other.header, t)!,
      controls: Color.lerp(controls, other.controls, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      selection: Color.lerp(selection, other.selection, t)!,
      selectionInactive: Color.lerp(selectionInactive, other.selectionInactive, t)!,
      folder: Color.lerp(folder, other.folder, t)!,
      currentLine: Color.lerp(currentLine, other.currentLine, t)!,
      gutter: Color.lerp(gutter, other.gutter, t)!,
      gutterActive: Color.lerp(gutterActive, other.gutterActive, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      textOnSelection: Color.lerp(textOnSelection, other.textOnSelection, t)!,
      syntaxKeyword: Color.lerp(syntaxKeyword, other.syntaxKeyword, t)!,
      syntaxString: Color.lerp(syntaxString, other.syntaxString, t)!,
      syntaxNumber: Color.lerp(syntaxNumber, other.syntaxNumber, t)!,
      syntaxComment: Color.lerp(syntaxComment, other.syntaxComment, t)!,
      syntaxType: Color.lerp(syntaxType, other.syntaxType, t)!,
      syntaxFunction: Color.lerp(syntaxFunction, other.syntaxFunction, t)!,
      syntaxVariable: Color.lerp(syntaxVariable, other.syntaxVariable, t)!,
      syntaxConstant: Color.lerp(syntaxConstant, other.syntaxConstant, t)!,
      syntaxOperator: Color.lerp(syntaxOperator, other.syntaxOperator, t)!,
      syntaxPunctuation: Color.lerp(syntaxPunctuation, other.syntaxPunctuation, t)!,
    );
  }
}

/// 便捷取色：`context.ide.textPrimary`。
///
/// 依赖 [ThemeData.extensions] 注册了 [IdePalette]（见 freeideaDarkTheme /
/// freeideaLightTheme）。在测试里若未套 MaterialApp 主题会断言失败。
extension IdePaletteContext on BuildContext {
  IdePalette get ide => Theme.of(this).extension<IdePalette>()!;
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

  /// CJK 字体回退族（内嵌 WenQuanYi Micro Hei，见 pubspec `fonts:` / fonts/）。
  ///
  /// 主字体（Roboto / JetBrainsMono）不含汉字，缺字形时 Flutter 会按此列表回退，
  /// 避免中文渲染成豆腐块。宿主已装系统 CJK 字体时，内嵌字体仍优先于 tofu。
  static const List<String> cjkFallback = <String>['WenQuanYiMicroHei'];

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
ThemeData freeideaDarkTheme() => _ideTheme(Brightness.dark, IdePalette.dark);

/// 应用浅色主题（New UI Light 初版）。
ThemeData freeideaLightTheme() => _ideTheme(Brightness.light, IdePalette.light);

/// 由 [palette] 构建一套完整主题。把色板注册进 `extensions`，供 `context.ide` 取用。
ThemeData _ideTheme(Brightness brightness, IdePalette palette) {
  final scheme = brightness == Brightness.dark
      ? ColorScheme.dark(
          primary: palette.accent,
          secondary: palette.accentHover,
          surface: palette.background,
          onSurface: palette.textPrimary,
          onPrimary: palette.textOnSelection,
        )
      : ColorScheme.light(
          primary: palette.accent,
          secondary: palette.accentHover,
          surface: palette.background,
          onSurface: palette.textPrimary,
          onPrimary: Colors.white,
        );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: palette.background,
    dividerColor: palette.borderSubtle,
    colorScheme: scheme,
    fontFamilyFallback: IdeFonts.cjkFallback,
    extensions: <ThemeExtension<dynamic>>[palette],
  );
  return base.copyWith(
    // New UI 下拉菜单：panel 底、圆角、紧凑行高。
    popupMenuTheme: PopupMenuThemeData(
      color: palette.header,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: BorderSide(color: palette.border),
      ),
      textStyle: TextStyle(
        fontSize: IdeFonts.uiSize,
        color: palette.textPrimary,
        fontFamilyFallback: IdeFonts.cjkFallback,
      ),
    ),
    // New UI 细滚动条。
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(palette.border.withValues(alpha: 0.6)),
      trackColor: const WidgetStatePropertyAll(Colors.transparent),
      radius: const Radius.circular(6),
      thickness: const WidgetStatePropertyAll(8),
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(color: palette.controls),
      textStyle: TextStyle(
        fontSize: 12,
        color: palette.textPrimary,
        fontFamilyFallback: IdeFonts.cjkFallback,
      ),
    ),
  );
}
