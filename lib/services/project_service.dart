// 项目级状态：当前打开的项目根路径 + 目录树懒加载 provider。
//
// M1 阶段：项目根默认取运行时的 `Directory.current`（`flutter run -d linux`
// 通常从项目根启动）。M3 起会加"最近打开"列表 + 目录选择对话框；届时把这里
// 换成从 settings 读取。
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fs_service.dart';

/// 当前项目根路径。M1 由 `Directory.current` 提供，未来通过 setRoot 修改。
final projectRootProvider =
    StateProvider<String>((ref) => Directory.current.path);

/// 目录懒加载：每个目录节点展开时按需拉取子项。
///
/// 用 [FutureProvider.autoDispose.family]：
/// - family key = 目录绝对路径
/// - autoDispose：折叠后自动释放，避免大项目占内存
final fileTreeProvider = FutureProvider.autoDispose
    .family<List<FileNode>, String>((ref, path) async {
  final fs = ref.watch(fsServiceProvider);
  return fs.readDir(path);
});
