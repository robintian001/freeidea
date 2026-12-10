// MaterialApp 与主题。
//
// 主题 / 色板 / 间距 token 全部收拢到 app/theme.dart（单一真源），组件里不再出现
// hex 字面量，颜色统一走 `context.ide`（IdePalette）。本装配点监听 themeModeProvider，
// 由 Settings 的 Dark/Light 切换即时驱动 MaterialApp.themeMode。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/settings.dart';
import 'package:freeidea/app/theme.dart';
import 'package:freeidea/workbench/idea_shell.dart';

class FreeideaApp extends ConsumerWidget {
  const FreeideaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'FreeIDEA',
      debugShowCheckedModeBanner: false,
      theme: freeideaLightTheme(),
      darkTheme: freeideaDarkTheme(),
      themeMode: themeMode,
      home: const IdeaShell(),
    );
  }
}
