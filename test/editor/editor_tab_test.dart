// EditorTabsNotifier 的 provider 级测试（不依赖 widget / Rust FFI）。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:freeidea/editor/editor_tab.dart';
import 'package:freeidea/project/file_node.dart';
import 'package:freeidea/services/editor_service.dart';
import 'package:freeidea/services/fs_service.dart';

import '../support/fake_editor_service.dart';
import '../support/fake_fs_service.dart';

void main() {
  late ProviderContainer container;
  late FakeEditorService svc;
  late FakeFsService fs;

  setUp(() {
    svc = FakeEditorService({
      '/a.dart': 'hello',
      '/b.dart': 'world',
    });
    fs = FakeFsService();
    container = ProviderContainer(
      overrides: [
        editorServiceProvider.overrideWithValue(svc),
        fsServiceProvider.overrideWithValue(fs),
      ],
    );
  });

  tearDown(() => container.dispose());

  EditorTabsNotifier notifier() =>
      container.read(editorTabsProvider.notifier);
  EditorTabsState state() => container.read(editorTabsProvider);

  test('openFile creates tab, activates it, syncs selectedFile', () {
    notifier().openFile('/a.dart');
    final s = state();
    expect(s.tabs.length, 1);
    expect(s.activeIndex, 0);
    expect(s.active!.path, '/a.dart');
    expect(s.active!.dirty, isFalse);
    expect(container.read(selectedFileProvider), '/a.dart');
    expect(svc.opened.length, 1);
  });

  test('openFile on same path is idempotent (activate only)', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/a.dart');
    expect(state().tabs.length, 1);
    expect(svc.opened.length, 1, reason: '不应重复开缓冲');
  });

  test('opening a second file activates it', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart');
    final s = state();
    expect(s.tabs.length, 2);
    expect(s.activeIndex, 1);
    expect(s.active!.path, '/b.dart');
  });

  test('setActive switches and syncs selectedFile', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart');
    notifier().setActive(0);
    expect(state().activeIndex, 0);
    expect(container.read(selectedFileProvider), '/a.dart');
  });

  test('closeAt removes tab and closes buffer', () {
    notifier().openFile('/a.dart');
    final id = state().tabs.first.bufferId;
    notifier().closeAt(0);
    final s = state();
    expect(s.tabs, isEmpty);
    expect(s.activeIndex, -1);
    expect(s.active, isNull);
    expect(container.read(selectedFileProvider), isNull);
    expect(svc.closed, contains(id));
  });

  test('closing active tab shifts index to previous', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart'); // active=1
    notifier().closeAt(1);
    final s = state();
    expect(s.tabs.length, 1);
    expect(s.activeIndex, 0);
    expect(s.active!.path, '/a.dart');
  });

  test('markDirty updates flag only when changed', () {
    notifier().openFile('/a.dart');
    notifier().markDirty('/a.dart', true);
    expect(state().active!.dirty, isTrue);
    notifier().markDirty('/a.dart', false);
    expect(state().active!.dirty, isFalse);
  });

  test('saveFile writes buffer text to disk and clears dirty', () {
    notifier().openFile('/a.dart');
    final id = state().active!.bufferId;
    svc.edit(id, const EditRange(0, 0, 0, 0), 'X'); // doc → 'Xhello'
    notifier().markDirty('/a.dart', true);

    expect(notifier().saveFile('/a.dart'), isTrue);
    expect(fs.writes, [('/a.dart', 'Xhello')]);
    expect(fs.disk['/a.dart'], 'Xhello');
    expect(state().active!.dirty, isFalse);
    expect(svc.saved, contains(id));
  });

  test('saveFile is a no-op when tab is not dirty', () {
    notifier().openFile('/a.dart');
    expect(notifier().saveFile('/a.dart'), isFalse);
    expect(fs.writes, isEmpty);
    expect(svc.saved, isEmpty);
  });

  test('saveActive saves the currently active tab', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart'); // active = /b.dart
    final bId = state().active!.bufferId;
    svc.edit(bId, const EditRange(0, 0, 0, 0), 'Z'); // doc → 'Zworld'
    notifier().markDirty('/b.dart', true);

    expect(notifier().saveActive(), isTrue);
    expect(fs.disk['/b.dart'], 'Zworld');
    expect(fs.writes.length, 1);
    expect(state().active!.dirty, isFalse);
  });

  test('saveAll writes every dirty tab and clears their flags', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart');
    final aId = state().tabs[0].bufferId;
    final bId = state().tabs[1].bufferId;
    svc.edit(aId, const EditRange(0, 0, 0, 0), 'A'); // 'Ahello'
    notifier().markDirty('/a.dart', true);
    svc.edit(bId, const EditRange(0, 0, 0, 0), 'B'); // 'Bworld'
    notifier().markDirty('/b.dart', true);

    expect(notifier().saveAll(), 2);
    expect(fs.disk['/a.dart'], 'Ahello');
    expect(fs.disk['/b.dart'], 'Bworld');
    expect(state().tabs.every((t) => !t.dirty), isTrue);
  });

  test('saveAll skips clean tabs', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart');
    notifier().markDirty('/b.dart', true);

    expect(notifier().saveAll(), 1);
    expect(fs.writes.map((w) => w.$1), ['/b.dart']);
  });

  test('closeActive closes the current tab', () {
    notifier().openFile('/a.dart');
    notifier().openFile('/b.dart'); // active = 1
    final bId = state().active!.bufferId;
    notifier().closeActive();
    expect(svc.closed, contains(bId));
    expect(state().tabs.length, 1);
    expect(state().active!.path, '/a.dart');
  });
}
