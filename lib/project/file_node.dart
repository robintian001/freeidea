// File Tree 相关的 UI 侧模型与状态。
//
// 数据模型直接复用 frb 生成的 [FileNode]（见 `lib/src/rust/api/fs.dart`），
// 这里只放：
// - 再导出（`show FileNode`），让 UI 层 import 本文件即可，不必感知 frb 路径
// - 展开状态 provider（`StateProvider.family<bool, String>`，key = 目录绝对路径）
// - 选中节点 provider（M1 单选；未来接多 Tab 编辑器时替换）
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:freeidea/src/rust/api/fs.dart' show FileNode;

/// 某个目录是否展开。默认 false。
final dirExpandedProvider =
    StateProvider.family<bool, String>((ref, path) => false);

/// 当前选中的文件节点（用于面包屑、状态栏预览）。
/// M1 只存路径字符串；M2 起接入编辑器时替换为 `EditorTab` 对象。
final selectedFileProvider = StateProvider<String?>((ref) => null);
