// MaterialApp 与主题。
//
// 主题色板沿用旧 main.dart（Darcula-like 深色）：
// - scaffoldBackgroundColor = #2B2B2B
// - dividerColor           = #3C3F41
// 未来 [FreeideaTheme] 会抽到独立文件，供 Settings 切换主题时替换。
import 'package:flutter/material.dart';

import 'package:freeidea/workbench/idea_shell.dart';

class FreeideaApp extends StatelessWidget {
  const FreeideaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FreeIDEA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF2B2B2B),
        dividerColor: const Color(0xFF3C3F41),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF4A88C7),
          surface: Color(0xFF2B2B2B),
        ),
      ),
      home: const IdeaShell(),
    );
  }
}
