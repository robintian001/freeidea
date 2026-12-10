// 项目视图右键菜单交互测试（New File / New Folder / Rename / Delete）。
//
// 用内存假 FsService 完全绕开 Rust FFI：变更直接改内存目录表，配合
// ref.invalidate(fileTreeProvider) 后树重取，断言渲染结果即可验证接线。
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:freeidea/app/theme.dart';
import 'package:freeidea/project/file_tree_actions.dart';
import 'package:freeidea/project/file_tree_widget.dart';
import 'package:freeidea/services/fs_service.dart';

String _base(String path) {
  final i = path.lastIndexOf(RegExp(r'[/\\]'));
  return i < 0 ? path : path.substring(i + 1);
}

/// 内存文件系统：readDir 返回该目录列表；增删改同步维护 [dirs]。
class _MemFs extends FsService {
  final Map<String, List<FileNode>> dirs;
  _MemFs(this.dirs);

  @override
  List<FileNode> readDir(String path) => dirs[path] ?? const <FileNode>[];

  @override
  bool exists(String path) {
    for (final list in dirs.values) {
      if (list.any((n) => n.path == path)) return true;
    }
    return false;
  }

  FileNode _mk(String dir, String name, bool isDir) => FileNode(
        name: name,
        path: joinPath(dir, name),
        isDir: isDir,
        size: BigInt.zero,
        modifiedMs: 0,
      );

  @override
  void newFile(String path) {
    final dir = parentDir(path);
    (dirs[dir] ??= <FileNode>[]).add(_mk(dir, _base(path), false));
  }

  @override
  void newDir(String path) {
    final dir = parentDir(path);
    (dirs[dir] ??= <FileNode>[]).add(_mk(dir, _base(path), true));
  }

  @override
  void delete(String path) {
    final dir = parentDir(path);
    dirs[dir]?.removeWhere((n) => n.path == path);
  }

  @override
  void rename(String from, String to) {
    final dir = parentDir(from);
    final list = dirs[dir] ?? <FileNode>[];
    final i = list.indexWhere((n) => n.path == from);
    if (i < 0) throw FsException('rename: source missing $from');
    final old = list[i];
    list[i] = _mk(dir, _base(to), old.isDir);
  }
}

Widget _host(FsService fs) {
  return ProviderScope(
    overrides: [fsServiceProvider.overrideWithValue(fs)],
    child: MaterialApp(
      theme: freeideaDarkTheme(),
      home: const Scaffold(
        body: SizedBox(
          width: 400,
          height: 600,
          child: FileTreeWidget(rootOverride: '/x'),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('right-click file shows full menu and New File creates item',
      (tester) async {
    final fs = _MemFs({
      '/x': [
        FileNode(
            name: 'a.txt',
            path: '/x/a.txt',
            isDir: false,
            size: BigInt.one,
            modifiedMs: 0),
      ],
    });
    await tester.pumpWidget(_host(fs));
    await tester.pumpAndSettle();

    // 文件行已用 SVG 图标（非 Material）。
    expect(find.byType(SvgPicture), findsWidgets);

    await tester.tap(find.text('a.txt'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('New File…'), findsOneWidget);
    expect(find.text('Rename…'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('New File…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'b.txt');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(find.text('b.txt'), findsOneWidget);
    expect(fs.dirs['/x']!.map((n) => n.name), containsAll(['a.txt', 'b.txt']));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete asks confirmation then removes item', (tester) async {
    final fs = _MemFs({
      '/x': [
        FileNode(
            name: 'a.txt',
            path: '/x/a.txt',
            isDir: false,
            size: BigInt.one,
            modifiedMs: 0),
      ],
    });
    await tester.pumpWidget(_host(fs));
    await tester.pumpAndSettle();

    await tester.tap(find.text('a.txt'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // 确认框出现，取消则不删。
    expect(find.textContaining('Delete "a.txt"'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('a.txt'), findsOneWidget);

    // 再次删除并确认。
    await tester.tap(find.text('a.txt'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('a.txt'), findsNothing);
    expect(fs.dirs['/x'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Rename replaces the node name', (tester) async {
    final fs = _MemFs({
      '/x': [
        FileNode(
            name: 'old.txt',
            path: '/x/old.txt',
            isDir: false,
            size: BigInt.one,
            modifiedMs: 0),
      ],
    });
    await tester.pumpWidget(_host(fs));
    await tester.pumpAndSettle();

    await tester.tap(find.text('old.txt'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename…'));
    await tester.pumpAndSettle();
    // 预填旧名。
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'old.txt');
    await tester.enterText(find.byType(TextField), 'new.txt');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();

    expect(find.text('new.txt'), findsOneWidget);
    expect(find.text('old.txt'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('right-click empty area offers only New actions', (tester) async {
    final fs = _MemFs({
      '/x': <FileNode>[],
    });
    await tester.pumpWidget(_host(fs));
    await tester.pumpAndSettle();

    // 空目录占位 '(empty)' 可右键，仅提供新建。
    await tester.tap(find.text('(empty)'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('New File…'), findsOneWidget);
    expect(find.text('New Folder…'), findsOneWidget);
    expect(find.text('Rename…'), findsNothing);
    expect(find.text('Delete'), findsNothing);

    await tester.tap(find.text('New Folder…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sub');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(find.text('sub'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
