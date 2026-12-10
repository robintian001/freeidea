// MaterialApp 与主题。
//
// 主题 / 色板 / 间距 token 全部收拢到 app/theme.dart（单一真源），
// 组件里不再出现 hex 字面量。未来 Settings 切主题时改 theme.dart 即可。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/workbench/idea_shell.dart';

class FreeideaApp extends StatelessWidget {
  const FreeideaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FreeIDEA',
      debugShowCheckedModeBanner: false,
      theme: freeideaDarkTheme(),
      home: const IdeaShell(),
    );
  }
}
