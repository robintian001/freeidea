// 文件类型矢量图标（New UI 彩色近似，见 assets/icons/filetypes/）。
//
// 按扩展名映射到一个 SVG 资源；未知回落 generic file。彩色图标自带配色，
// 不随主题染色——目录图标仍走 Material（随 ide.folder 自适应 light/dark），
// 故本文件只负责"文件"，目录由 file_tree_widget 自行渲染。
//
// 日后想换官方 file-icons 全集：把同名 SVG 丢进 assets/icons/filetypes/ 覆盖即可，
// 无需改本文件（除非新增扩展名分支）。
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

const String _assetDir = 'assets/icons/filetypes';

/// 按文件名返回一个文件类型图标组件。[size] 为渲染边长（默认 16，树 / Tab 用）。
Widget fileTypeIcon(String name, {double size = 16}) {
  return SvgPicture.asset(
    _svgAssetFor(name),
    width: size,
    height: size,
    allowDrawingOutsideViewBox: false,
    // 资源缺失 / 解析失败时占位而非抛异常，保证树与 Tab 不崩。
    errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
  );
}

String _svgAssetFor(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.dart')) return '$_assetDir/dart.svg';
  if (lower.endsWith('.rs')) return '$_assetDir/rust.svg';
  if (lower.endsWith('.md')) return '$_assetDir/markdown.svg';
  if (lower.endsWith('.toml')) return '$_assetDir/toml.svg';
  if (lower.endsWith('.yaml') || lower.endsWith('.yml')) {
    return '$_assetDir/yaml.svg';
  }
  if (lower.endsWith('.json')) return '$_assetDir/json.svg';
  if (lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.svg')) {
    return '$_assetDir/image.svg';
  }
  return '$_assetDir/file.svg';
}
