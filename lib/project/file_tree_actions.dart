// 项目视图右键菜单动作（New File / New Folder / Rename / Delete）。
//
// 通过 [FsService] 落到 Rust fs API（见 `rust/src/api/fs.rs`），改完 invalidate
// 对应目录的 [fileTreeProvider] 触发重取刷新。删除/重命名命中已打开文件时顺带关掉
// 其 Tab，避免编辑器指向失效路径。fs 抛 [FsException] 时以 SnackBar 反馈，不静默。
//
// UI 走 New UI 观感：弹层色继承 popupMenuTheme；输入/确认对话框复用主题色板 token。
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/project/file_node.dart';
import 'package:freeidea/services/fs_service.dart';
import 'package:freeidea/services/project_service.dart';

enum _TreeAction { newFile, newFolder, rename, delete }

/// 取父目录（末段去掉）。根层（如 `/xxx`）返回 `/`；无分隔符原样返回。
String parentDir(String path) {
  final i = path.lastIndexOf(RegExp(r'[/\\]'));
  if (i < 0) return path;
  if (i == 0) return path.substring(0, 1);
  return path.substring(0, i);
}

/// 拼目录 + 名称，避免重复分隔符。
String joinPath(String dir, String name) {
  if (dir.isEmpty) return name;
  final endsSep = dir.endsWith('/') || dir.endsWith(r'\');
  return endsSep ? '$dir$name' : '$dir${Platform.pathSeparator}$name';
}

/// 弹出文件树右键菜单并执行所选动作。
///
/// [node] 非空 = 右键某个节点（目录动作目标为其自身，文件为其父目录，且可
/// Rename/Delete）；[node] 为空时用 [dirPath] 作为目标目录，仅提供新建（空白区右键）。
Future<void> showFileTreeContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  FileNode? node,
  String? dirPath,
  required Offset position,
}) async {
  final bool isDir = node?.isDir ?? true;
  final bool hasNode = node != null;
  final String targetDir = node == null
      ? (dirPath ?? '')
      : (isDir ? node.path : parentDir(node.path));

  final action = await showMenu<_TreeAction>(
    context: context,
    position: RelativeRect.fromLTRB(
        position.dx, position.dy, position.dx + 1, position.dy + 1),
    items: [
      _item(_TreeAction.newFile, Icons.note_add_outlined, 'New File…'),
      _item(_TreeAction.newFolder, Icons.create_new_folder_outlined,
          'New Folder…'),
      if (hasNode) const PopupMenuDivider(),
      if (hasNode)
        _item(_TreeAction.rename, Icons.drive_file_rename_outline, 'Rename…'),
      if (hasNode)
        _item(_TreeAction.delete, Icons.delete_outline, 'Delete',
            color: Colors.redAccent),
    ],
  );
  if (action == null || !context.mounted) return;

  final fs = ref.read(fsServiceProvider);
  switch (action) {
    case _TreeAction.newFile:
      final name = await _promptName(
        context,
        title: 'New File',
        initial: '',
        confirmLabel: 'Create',
      );
      if (name == null || !context.mounted) return;
      _apply(
        context: context,
        ref: ref,
        op: () => fs.newFile(joinPath(targetDir, name)),
        invalidateDir: targetDir,
      );
    case _TreeAction.newFolder:
      final name = await _promptName(
        context,
        title: 'New Folder',
        initial: '',
        confirmLabel: 'Create',
      );
      if (name == null || !context.mounted) return;
      _apply(
        context: context,
        ref: ref,
        op: () => fs.newDir(joinPath(targetDir, name)),
        invalidateDir: targetDir,
      );
    case _TreeAction.rename:
      final oldName = node!.name;
      final newName = await _promptName(
        context,
        title: 'Rename $oldName',
        initial: oldName,
        confirmLabel: 'Rename',
      );
      if (newName == null || !context.mounted) return;
      if (newName == oldName) return;
      final to = joinPath(targetDir, newName);
      _apply(
        context: context,
        ref: ref,
        op: () {
          fs.rename(node.path, to);
          _closeTabIfOpen(ref, node.path);
        },
        invalidateDir: targetDir,
      );
    case _TreeAction.delete:
      final ok = await _confirmDelete(
        context,
        name: node!.name,
        isDir: isDir,
      );
      if (!ok || !context.mounted) return;
      _apply(
        context: context,
        ref: ref,
        op: () {
          fs.delete(node.path);
          _closeTabIfOpen(ref, node.path);
          if (ref.read(selectedFileProvider) == node.path) {
            ref.read(selectedFileProvider.notifier).state = null;
          }
        },
        invalidateDir: targetDir,
      );
  }
}

PopupMenuEntry<_TreeAction> _item(
  _TreeAction value,
  IconData icon,
  String label, {
  Color? color,
}) {
  return PopupMenuItem<_TreeAction>(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 10),
        Text(label, style: color != null ? TextStyle(color: color) : null),
      ],
    ),
  );
}

/// 执行一次 fs 变更：try/catch → 失败 SnackBar，成功 invalidate 目录刷新。
void _apply({
  required BuildContext context,
  required WidgetRef ref,
  required void Function() op,
  required String invalidateDir,
}) {
  try {
    op();
  } on FsException catch (e) {
    _notify(context, e.message);
    return;
  }
  ref.invalidate(fileTreeProvider(invalidateDir));
}

void _closeTabIfOpen(WidgetRef ref, String path) {
  final tabs = ref.read(editorTabsProvider).tabs;
  final i = tabs.indexWhere((t) => t.path == path);
  if (i >= 0) ref.read(editorTabsProvider.notifier).closeAt(i);
}

void _notify(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ),
  );
}

Future<String?> _promptName(
  BuildContext context, {
  required String title,
  required String initial,
  required String confirmLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      title: title,
      initial: initial,
      confirmLabel: confirmLabel,
    ),
  );
}

Future<bool> _confirmDelete(
  BuildContext context, {
  required String name,
  required bool isDir,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _ConfirmDialog(
      title: 'Delete ${isDir ? 'Folder' : 'File'}',
      message: isDir
          ? 'Delete "$name" and all of its contents? This cannot be undone.'
          : 'Delete "$name"? This cannot be undone.',
      confirmLabel: 'Delete',
    ),
  );
  return result ?? false;
}

/// New UI 风格输入对话框：单行名称输入，回车提交，非法（空 / 含分隔符）时禁用确认。
class _NameDialog extends StatefulWidget {
  final String title;
  final String initial;
  final String confirmLabel;

  const _NameDialog({
    required this.title,
    required this.initial,
    required this.confirmLabel,
  });

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _valid {
    final t = _controller.text.trim();
    return t.isNotEmpty && !t.contains('/') && !t.contains(r'\');
  }

  void _submit() {
    if (_valid) Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Dialog(
      backgroundColor: ide.header,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: BorderSide(color: ide.border),
      ),
      child: SizedBox(
        width: 360,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ide.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                autofocus: true,
                onSubmitted: (_) => _submit(),
                onChanged: (_) => setState(() {}),
                cursorColor: ide.accent,
                style: TextStyle(color: ide.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: ide.controls,
                  hintText: 'name',
                  hintStyle: TextStyle(color: ide.textFaint),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: ide.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: ide.accent),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('Cancel',
                        style: TextStyle(color: ide.textSecondary)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: ide.accent,
                      foregroundColor: ide.textOnSelection,
                      disabledBackgroundColor: ide.controls,
                      disabledForegroundColor: ide.textFaint,
                    ),
                    onPressed: _valid ? _submit : null,
                    child: Text(widget.confirmLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// New UI 风格确认对话框（删除用，确认按钮红色）。
class _ConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;

  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Dialog(
      backgroundColor: ide.header,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: BorderSide(color: ide.border),
      ),
      child: SizedBox(
        width: 360,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ide.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(color: ide.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child:
                        Text('Cancel', style: TextStyle(color: ide.textSecondary)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(confirmLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
