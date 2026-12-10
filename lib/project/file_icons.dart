// 文件类型矢量图标（JetBrains New UI 官方 expui 图标，见 assets/icons/filetypes/）。
//
// 图标直接取自 intellij-community `platform/icons/src/expui/fileTypes/`（Apache 2.0），
// 16x16 自包含、无外部依赖；generic file 用官方 `unknown`，rust 用 `language/rust`。
// 每个图标都带 light / `_dark` 成对变体，这里按当前主题亮度选用。
//
// 目录图标仍走 Material（随 ide.folder 自适应 light/dark），故本文件只负责"文件"，
// 目录由 file_tree_widget 自行渲染。
//
// 日后想换更多官方 file-icons：把同名 SVG（含 _dark）丢进 assets/icons/filetypes/
// 覆盖即可，无需改本文件（除非新增扩展名分支）。
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

const String _assetDir = 'assets/icons/filetypes';

/// 按文件名返回一个文件类型图标组件。[size] 为渲染边长（默认 16，树 / Tab 用）。
///
/// 图标资源自带配色，不随主题染色；仅按 [Brightness] 切换 light / `_dark` 变体。
Widget fileTypeIcon(String name, {double size = 16}) {
  return Builder(
    builder: (context) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return SvgPicture.asset(
        '$_assetDir/${_svgKeyFor(name)}${dark ? '_dark' : ''}.svg',
        width: size,
        height: size,
        allowDrawingOutsideViewBox: false,
        // 资源缺失 / 解析失败时占位而非抛异常，保证树与 Tab 不崩。
        errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
      );
    },
  );
}

/// 返回图标资源名（不含扩展名与 `_dark` 后缀）；实际路径由 [fileTypeIcon] 拼。
///
/// 图标取自 intellij-community `expui/fileTypes`（`js`/`ts` 源自 javaScript/typeScript，
/// `csharp` 源自 Csharp，`swift` 源自 swiftLang，`python`/`go`/`kotlin`/`php`/`ruby` 源自
/// `language/`）。未命中任何已知扩展名时回落 `file`（官方 unknown）。
String _svgKeyFor(String name) {
  final lower = name.toLowerCase();

  // 无扩展名 / 特殊文件名优先按整名匹配。
  if (lower == 'dockerfile') return 'docker';
  if (lower == '.gitignore' || lower == '.gitattributes' || lower == '.gitmodules') {
    return 'gitignore';
  }

  // 复合后缀先判（在通用 .ts 之前）。
  if (lower.endsWith('.tsx')) return 'ts';
  if (lower.endsWith('.jsx')) return 'js';
  if (lower.endsWith('.htm') || lower.endsWith('.html') || lower.endsWith('.xhtml')) {
    return 'html';
  }
  if (lower.endsWith('.py') || lower.endsWith('.pyw')) return 'python';
  if (lower.endsWith('.kt') || lower.endsWith('.kts')) return 'kotlin';
  if (lower.endsWith('.sh') ||
      lower.endsWith('.bash') ||
      lower.endsWith('.zsh') ||
      lower.endsWith('.fish')) {
    return 'shell';
  }
  if (lower.endsWith('.cpp') ||
      lower.endsWith('.cc') ||
      lower.endsWith('.cxx') ||
      lower.endsWith('.hpp') ||
      lower.endsWith('.hh')) {
    return 'cpp';
  }
  if (lower.endsWith('.zip') ||
      lower.endsWith('.tar') ||
      lower.endsWith('.gz') ||
      lower.endsWith('.tgz') ||
      lower.endsWith('.rar') ||
      lower.endsWith('.7z')) {
    return 'archive';
  }

  // 单后缀。
  if (lower.endsWith('.dart')) return 'dart';
  if (lower.endsWith('.rs')) return 'rust';
  if (lower.endsWith('.md')) return 'markdown';
  if (lower.endsWith('.toml')) return 'toml';
  if (lower.endsWith('.yaml') || lower.endsWith('.yml')) return 'yaml';
  if (lower.endsWith('.json')) return 'json';
  if (lower.endsWith('.ts')) return 'ts';
  if (lower.endsWith('.js')) return 'js';
  if (lower.endsWith('.java')) return 'java';
  if (lower.endsWith('.go')) return 'go';
  if (lower.endsWith('.rb')) return 'ruby';
  if (lower.endsWith('.php')) return 'php';
  if (lower.endsWith('.css')) return 'css';
  if (lower.endsWith('.xml')) return 'xml';
  if (lower.endsWith('.sql')) return 'sql';
  if (lower.endsWith('.csv')) return 'csv';
  if (lower.endsWith('.vue')) return 'vue';
  if (lower.endsWith('.gradle')) return 'gradle';
  if (lower.endsWith('.properties')) return 'properties';
  if (lower.endsWith('.c')) return 'c';
  if (lower.endsWith('.cs')) return 'csharp';
  if (lower.endsWith('.swift')) return 'swift';
  if (lower.endsWith('.pl') || lower.endsWith('.pm')) return 'perl';
  if (lower.endsWith('.txt')) return 'text';
  if (lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.bmp') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.ico') ||
      lower.endsWith('.svg')) {
    return 'image';
  }
  return 'file';
}
