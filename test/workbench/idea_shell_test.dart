// IdeaShell 渲染冒烟测试。
//
// 目的：M1 拆分后，验证 workbench 骨架（MenuBar / Toolbar / Breadcrumb /
// ProjectView / EditorArea / Terminal 面板 / StatusBar）能装配起来并渲染出
// 预期的静态文本，同时验证 FileTreeWidget 会消费 fsServiceProvider 返回的
// 节点。测试用假 FsService 覆盖 provider，避免依赖 Rust FFI 与真实磁盘。
//
// 断言刻意只覆盖文案，不锁死布局尺寸，方便后续视觉微调。
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart' show TerminalView;
import 'package:re_editor/re_editor.dart' show CodeEditor;
import 'package:freeidea/app/freeidea_app.dart';
import 'package:freeidea/app/settings.dart';
import 'package:freeidea/editor/code_editor.dart';
import 'package:freeidea/editor/editor_area.dart';
import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/editor/find_bar.dart';
import 'package:freeidea/services/editor_service.dart';
import 'package:freeidea/services/fs_service.dart';
import 'package:freeidea/services/project_service.dart';
import 'package:freeidea/services/psi_service.dart';
import 'package:freeidea/services/terminal_service.dart';

import '../support/fake_editor_service.dart';
import '../support/fake_psi_service.dart';
import '../support/fake_terminal_service.dart';

class _FakeFsService extends FsService {
  final List<(String, String)> writes = [];
  final Map<String, String> disk = {};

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

  @override
  void write(String path, String content) {
    writes.add((path, content));
    disk[path] = content;
  }
}

Widget _wrap(Widget child, {required List<Override> overrides}) {
  return ProviderScope(overrides: overrides, child: child);
}

void main() {
  // projectRootProvider 是 StateProvider，overrideWith 需要一个 builder。
  final rootOverride = projectRootProvider.overrideWith((_) => '/fake/root');
  // 默认给一个空 span 的假 PsiService，避免未初始化 RustLib 的 widget 测试里
  // 报 flutter_rust_bridge not initialized 噪声；需断言上色的用例自行重新 override。
  final psiOverride =
      psiServiceProvider.overrideWithValue(FakePsiService());

  setUp(() {
    // 默认 widget test 页面 800x600，TopMenuBar 的菜单项会横向溢出，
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
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        terminalServiceProvider.overrideWithValue(FakeTerminalService()),
        rootOverride,
      ],
    ));
    await tester.pumpAndSettle();
    // Menu bar
    expect(find.text('File'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);

    // Terminal panel (fake service auto-opens "Terminal 1") + StatusBar
    expect(find.text('Terminal 1'), findsOneWidget);
    expect(find.text('master*'), findsOneWidget);

    // Project view: fake top-level tree
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('rust'), findsOneWidget);
    expect(find.text('pubspec.yaml'), findsOneWidget);

    // Root name derived from projectRootProvider ('/fake/root' -> 'root')
    expect(find.text('root'), findsWidgets);
  });

  testWidgets('Terminal stripe collapses and reopens, shell stays alive',
      (tester) async {
    final fake = FakeTerminalService();
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        terminalServiceProvider.overrideWithValue(fake),
        rootOverride,
      ],
    ));
    await tester.pumpAndSettle();

    // 初始展开：面板渲染，会话由 fake 起一个。
    expect(find.byType(TerminalView), findsOneWidget);
    expect(fake.startedCwds.length, 1);

    // 点左侧条 Terminal 图标→折叠，视图卸载。
    await tester.tap(find.byIcon(Icons.terminal));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsNothing);

    // 再点→重开；会话在 provider 里跨折叠存活，不应新建 PTY。
    await tester.tap(find.byIcon(Icons.terminal));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    expect(find.text('Terminal 1'), findsOneWidget);
    expect(fake.startedCwds.length, 1, reason: '重开应复用原会话，不起新 PTY');
  });

  testWidgets('Clicking a directory expands and loads children lazily',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
      ],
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
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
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

  testWidgets('File > Save persists the active buffer and clears dirty UI',
      (tester) async {
    final fs = _FakeFsService();
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(fs),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();

    // 打开 main.dart。
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    // 模拟一次编辑：改缓冲内容并置脏（绕开直接驱动 re_editor 文本框）。
    final id = container.read(editorTabsProvider).active!.bufferId;
    editor.edit(id, const EditRange(0, 0, 0, 0), 'X'); // 'Xvoid main() {}'
    container.read(editorTabsProvider.notifier).markDirty(
          '/fake/root/lib/main.dart',
          true,
        );
    await tester.pumpAndSettle();

    // 状态栏出现未保存计数。
    expect(find.text('1 unsaved'), findsOneWidget);

    // 打开 File 菜单并点击 Save。
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // 写盘发生、脏位清除、计数消失。
    expect(fs.writes, [
      ('/fake/root/lib/main.dart', 'Xvoid main() {}'),
    ]);
    expect(container.read(editorTabsProvider).active!.dirty, isFalse);
    expect(find.text('1 unsaved'), findsNothing);
  });

  testWidgets('Edit menu exposes Undo/Redo/Find and tracks active controller',
      (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    // 未开文件时无激活控制器。
    expect(container.read(activeEditorRegistryProvider).controller, isNull);

    // 打开 main.dart 后，编辑器控制器注册到 provider。
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();
    expect(
        container.read(activeEditorRegistryProvider).controller, isNotNull);

    // Edit 下拉渲染四项（Undo/Redo/Find/Replace）。
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Redo'), findsOneWidget);
    expect(find.text('Find...'), findsOneWidget);
    expect(find.text('Replace...'), findsOneWidget);
    // 打开文件后查找控制器已注册。
    expect(
        container.read(activeEditorRegistryProvider).findController, isNotNull);
  });

  testWidgets('Edit > Find opens the New UI find bar and binds input',
      (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() { main(); }',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    final findController =
        container.read(activeEditorRegistryProvider).findController!;
    // 未唤起时查找栏内容隐藏（IdeaFindBar 常驻但 value==null 时不渲染输入框）。
    expect(find.text('Find'), findsNothing);

    // Edit > Find... 唤起查找栏（findMode 同步置 value）。
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find...'));
    await tester.pumpAndSettle();
    expect(findController.value, isNotNull);
    expect(find.text('Find'), findsOneWidget);

    // 查找输入框绑定到控制器的 findInputController，输入同步回填 pattern。
    final field = find
        .descendant(
            of: find.byType(IdeaFindBar), matching: find.byType(TextField))
        .first;
    await tester.enterText(field, 'main');
    await tester.pumpAndSettle();
    expect(findController.findInputController.text, 'main');
    expect(findController.value!.option.pattern, 'main');

    // 点 Close 关闭查找栏（value 置 null，输入框消失）。
    await tester.tap(find.descendant(
      of: find.byType(IdeaFindBar),
      matching: find.byIcon(Icons.close),
    ));
    await tester.pumpAndSettle();
    expect(findController.value, isNull);
    expect(find.text('Find'), findsNothing);
  });

  testWidgets('Edit > Undo reverts a real edit in the active editor',
      (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    final controller =
        container.read(activeEditorRegistryProvider).controller!;
    final original = controller.text;

    // 直接驱动控制器产生一次可撤销的编辑。
    controller.moveCursorToPageEnd();
    controller.deleteBackward();
    await tester.pumpAndSettle();
    expect(controller.canUndo, isTrue);
    expect(controller.text, isNot(original));

    // 打开 Edit 并点 Undo。
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    // 文本回到原始内容，证明菜单确实派发到激活编辑器。
    expect(controller.text, original);
  });

  testWidgets('Tab context menu closes other / all tabs', (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
      '/fake/root/pubspec.yaml': 'name: freeidea',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();

    // 打开两个文件：pubspec.yaml（根级直接可见）+ lib/main.dart。
    await tester.tap(find.text('pubspec.yaml'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    expect(container.read(editorTabsProvider).tabs.length, 2);

    // 右键 main.dart Tab → Close Other Tabs → 仅剩 main.dart。
    await tester.tap(
      find.descendant(
          of: find.byType(EditorArea), matching: find.text('main.dart')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Close Other Tabs'), findsOneWidget);
    await tester.tap(find.text('Close Other Tabs'));
    await tester.pumpAndSettle();
    var state = container.read(editorTabsProvider);
    expect(state.tabs.length, 1);
    expect(state.active!.path, '/fake/root/lib/main.dart');

    // 重新打开 pubspec.yaml，再右键 → Close All Tabs → 清空。
    await tester.tap(find.text('pubspec.yaml'));
    await tester.pumpAndSettle();
    expect(container.read(editorTabsProvider).tabs.length, 2);
    await tester.tap(
      find.descendant(
          of: find.byType(EditorArea), matching: find.text('pubspec.yaml')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close All Tabs'));
    await tester.pumpAndSettle();
    expect(container.read(editorTabsProvider).tabs, isEmpty);
  });

  testWidgets('Status bar encoding chip opens menu and updates label',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
      ],
    ));
    await tester.pumpAndSettle();

    // 默认显示 UTF-8 / 4 spaces / Plain Text（无文件）。
    expect(find.text('UTF-8'), findsOneWidget);
    expect(find.text('4 spaces'), findsOneWidget);
    expect(find.text('Plain Text'), findsOneWidget);

    // 点编码片段→弹出下拉→选 UTF-16。
    await tester.tap(find.text('UTF-8'));
    await tester.pumpAndSettle();
    expect(find.text('ISO-8859-1'), findsOneWidget); // 菜单选项已展开
    await tester.tap(find.text('UTF-16'));
    await tester.pumpAndSettle();

    // 标签更新为 UTF-16，UTF-8 不再可见。
    expect(find.text('UTF-16'), findsOneWidget);
    expect(find.text('UTF-8'), findsNothing);
  });

  testWidgets('Settings dialog changes editor font size live', (tester) async {
    final editor = FakeEditorService({
      '/fake/root/lib/main.dart': 'void main() {}',
    });
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
        editorServiceProvider.overrideWithValue(editor),
        psiOverride,
      ],
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    // 默认字号 13。
    expect(
      tester.widget<CodeEditor>(find.byType(CodeEditor)).style!.fontSize,
      13.0,
    );

    // 点左侧条设置齿轮→弹出 Settings。
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Font size'), findsOneWidget);

    // 点 + 增字号→编辑器 style 即时变化（终端头部也有 Icons.add，限定到 Dialog 内）。
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byIcon(Icons.add),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<CodeEditor>(find.byType(CodeEditor)).style!.fontSize,
      14.0,
    );
    expect(container.read(editorFontSizeProvider), 14.0);

    // Done 关闭后设置仍持久（不回落）。
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
    expect(container.read(editorFontSizeProvider), 14.0);
  });

  testWidgets('Settings theme switch flips dark/light live', (tester) async {
    await tester.pumpWidget(_wrap(
      const FreeideaApp(),
      overrides: [
        fsServiceProvider.overrideWithValue(_FakeFsService()),
        rootOverride,
      ],
    ));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EditorArea)),
    );
    // 默认深色。
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      Theme.of(tester.element(find.byType(EditorArea))).brightness,
      Brightness.dark,
    );

    // 齿轮→Settings→展开主题下拉→选 Light。
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Dark (New UI)'), findsOneWidget);
    await tester.tap(find.text('Dark (New UI)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    // provider + MaterialApp + 当前主题亮度均切为 light。
    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
    expect(
      Theme.of(tester.element(find.byType(EditorArea))).brightness,
      Brightness.light,
    );
  });
}
