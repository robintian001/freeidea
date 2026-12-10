// FileTreeWidget 布局回归测试。
//
// 运行验收时发现两类问题：
// 1) 大目录展开时未滚动的 Column 超出固定高度触发纵向 RenderFlex overflow；
// 2) 窗口变窄 / 缩进层级深时，行内固定宽度 + 不换行的长名撑爆横向 Row。
// 用大量文件 / 超长名 + 固定小视口断言无 overflow 异常。
//
// 注意：测试 harness 必须用 Align（loose 约束）包住 SizedBox，否则 Material 会
// 把 tight 全屏约束透传下去，SizedBox 的 enforce 无法缩小 → 宽度约束形同虚设，
// 测不到真正的窄视口溢出。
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

class _LongNameFs extends FsService {
  /// 一个长名目录 + 一个长名文件，窄宽度下旧布局会横向撑爆 Row。
  @override
  List<FileNode> readDir(String path) => [
        FileNode(
          name: 'a_really_long_directory_name_that_should_truncate',
          path: '$path/adir',
          isDir: true,
          size: BigInt.zero,
          modifiedMs: 0,
        ),
        FileNode(
          name: 'a_really_long_file_name_that_should_truncate.dart',
          path: '$path/alongfile.dart',
          isDir: false,
          size: BigInt.zero,
          modifiedMs: 0,
        ),
      ];

  @override
  bool exists(String path) => true;
}

/// 用一个真正生效的固定视口挂载 FileTreeWidget：Align 提供 loose 约束，
/// 使 SizedBox 的尺寸约束不被上层 tight 全屏约束覆盖。
Widget _host(FsService fs, {required double width, required double height}) {
  return ProviderScope(
    overrides: [fsServiceProvider.overrideWithValue(fs)],
    child: Theme(
      data: freeideaDarkTheme(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: height,
              child: FileTreeWidget(rootOverride: '/x'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('large directory scrolls instead of overflowing', (tester) async {
    await tester.pumpWidget(_host(_BigDirFs(80), width: 250, height: 300));
    await tester.pumpAndSettle();

    // 顶层可滚动，且首个文件项已渲染。
    expect(find.byType(SingleChildScrollView), findsWidgets);
    expect(find.text('f0.dart'), findsOneWidget);

    // 80 项远超 300px 视口：无 overflow 断言即证明修复生效。
    expect(tester.takeException(), isNull);
  });

  testWidgets('long names truncate instead of overflowing at narrow width',
      (tester) async {
    await tester.pumpWidget(
      _host(_LongNameFs(), width: 160, height: 200),
    );
    await tester.pumpAndSettle();

    // 先坐实视口确实被限到 160（否则测的是无界宽度，形同虚设）。
    expect(
      tester.getSize(find.byType(SingleChildScrollView).first).width,
      160.0,
    );
    // 长名目录行 + 文件行都已渲染。
    expect(
      find.text('a_really_long_file_name_that_should_truncate.dart'),
      findsOneWidget,
    );

    // 窄视口 + 超长名：无 overflow 断言即证明 Flexible 生效。
    expect(tester.takeException(), isNull);
  });
}
