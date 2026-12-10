// IdeaShell 渲染冒烟测试。
//
// 目的：M1 拆分后，验证 workbench 骨架（MenuBar / Toolbar / Breadcrumb /
// ProjectView / EditorArea / Terminal 面板 / StatusBar）能装配起来并渲染出
// 预期的静态文本，同时验证 FileTreeWidget 会消费 fsServiceProvider 返回的
// 节点。测试用假 FsService 覆盖 provider，避免依赖 Rust FFI 与真实磁盘。
//
// 断言刻意只覆盖文案，不锁死布局尺寸，方便后续视觉微调。
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeidea/app/freeidea_app.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/services/editor_service.dart';
import 'package:freeidea/services/fs_service.dart';
import 'package:freeidea/services/project_service.dart';

import '../support/fake_editor_service.dart';

class _FakeFsService extends FsService {
  const _FakeFsService();

  static FileNode _dir(String name, String path) => FileNode(
        name: name,
        path: path,
        isDir: true,
        size: BigInt.zero,
        modifiedMs: 0,
      );

  static FileNode _file(String name, String path, int size) => FileNode(
        name: name,
        path: path,
        isDir: false,
        size: BigInt.from(size),
        modifiedMs: 0,
      );

  @override
  List<FileNode> readDir(String path) {
    if (path == '/fake/root') {
      return [
        _dir('lib', '/fake/root/lib'),
        _dir('rust', '/fake/root/rust'),
        _file('pubspec.yaml', '/fake/root/pubspec.yaml', 512),
      ];
    }
    if (path == '/fake/root/lib') {
      return [
        _file('main.dart', '/fake/root/lib/main.dart', 42),
      ];
    }
    return const [];
  }

  @override
  bool exists(String path) => true;

  @override
  String readHead(String path, {int maxBytes = 4096}) => '';
}

Widget _wrap(Widget child, {required List<Override> overrides}) {
  return ProviderScope(overrides: overrides, child: child);
}

void main() {
  final fakeOverrides = <Override>[
    fsServiceProvider.overrideWithValue(const _FakeFsService()),
  ];

  // projectRootProvider 是 StateProvider，overrideWith 需要一个 builder。
  // 用非 const 列表在 setUp 里现拼。
  final rootOverride =
      projectRootProvider.overrideWith((_) => '/fake/root');

  setUp(() {
    // 默认 widget test 页面 800x600，TopMenuBar 的 12 个菜单项会横向溢出 129px，
    // 导致断言前就有 rendering exception。把窗口人为刷大。
    final binding = TestWidgetsFlutterBinding.instance;
    binding.window.physicalSizeTestValue = const Size(2400, 1600);
    binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(binding.window.clearPhysicalSizeTestValue);
    addTearDown(binding.window.clearDevicePixelRatioTestValue);
  });
  testWidgets('Renders workbench chrome without touching Rust FFI',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [...fakeOverrides, rootOverride],
    ));
    await tester.pumpAndSettle();
    // Menu bar
    expect(find.text('File'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);

    // Terminal panel + StatusBar
    expect(find.text('TERMINAL'), findsOneWidget);
    expect(find.text('master*'), findsOneWidget);

    // Project view: fake top-level tree
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('rust'), findsOneWidget);
    expect(find.text('pubspec.yaml'), findsOneWidget);

    // Root name derived from projectRootProvider ('/fake/root' -> 'root')
    expect(find.text('root'), findsWidgets);
  });

  testWidgets('Clicking a directory expands and loads children lazily',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [...fakeOverrides, rootOverride],
    ));
    await tester.pumpAndSettle();

    // 展开前 main.dart 不可见（未拉取 /fake/root/lib）
    expect(find.text('main.dart'), findsNothing);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsOneWidget);
  });

  testWidgets('Clicking a file opens a buffer-backed editor tab',
      (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        ...fakeOverrides,
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
      ],
    ));
    await tester.pumpAndSettle();

    // 未开文件时无编辑器。
    expect(find.byType(CodeEditorWidget), findsNothing);

    // 展开 lib 并点击 main.dart。
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    // 打开一个 Tab 且内容区渲染出 buffer 驱动的编辑器。
    expect(find.byType(CodeEditorWidget), findsOneWidget);
    expect(editor.opened.length, 1);
  });
}
