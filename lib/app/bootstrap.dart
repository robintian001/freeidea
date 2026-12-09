// 应用启动装配。
//
// 顺序：
// 1. WidgetsFlutterBinding.ensureInitialized()
// 2. RustLib.init()（frb 加载 cdylib、注册 isolate）
// 3. 用 ProviderScope 包住 FreeideaApp，注入 Riverpod 服务图
//
// 未来这里会加：Settings 预加载、日志器初始化、崩溃上报。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/src/rust/frb_generated.dart';

import 'freeidea_app.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  runApp(const ProviderScope(child: FreeideaApp()));
}
