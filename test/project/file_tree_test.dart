// FileTreeWidget 滚动回归测试。
//
// 运行验收时发现：大目录展开时未滚动的 Column 会超出固定高度触发
// RenderFlex overflow。此测用大量文件 + 小视口断言包了可滚动容器且无溢出异常。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeidea/app/theme.dart';
import 'package:freeidea/project/file_tree_widget.dart';
import 'package:freeidea/services/fs_service.dart';

class _BigDirFs extends FsService {
  final int count;
  _BigDirFs(this.count);

  @override
  List<FileNode> readDir(String path) => [
        for (var i = 0; i < count; i++)
          FileNode(
            name: 'f$i.dart',
            path: '$path/f$i.dart',
            isDir: false,
            size: BigInt.from(i),
            modifiedMs: 0,
          ),
      ];

  @override
  bool exists(String path) => true;
}

void main() {
  testWidgets('large directory scrolls instead of overflowing', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [fsServiceProvider.overrideWithValue(_BigDirFs(80))],
        child: Theme(
          data: freeideaDarkTheme(),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: Material(
              child: SizedBox(
                width: 250,
                height: 300,
                child: FileTreeWidget(rootOverride: '/x'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 顶层可滚动，且首个文件项已渲染。
    expect(find.byType(SingleChildScrollView), findsWidgets);
    expect(find.text('f0.dart'), findsOneWidget);

    // 80 项远超 300px 视口：无 overflow 断言即证明修复生效。
    expect(tester.takeException(), isNull);
  });
}
