// M1 冒烟集成测试：应用能启动、workbench chrome（菜单 / 工具栏 / 终端占位）渲染到位。
//
// 注意：本测试依赖 WSLg / Linux Desktop 环境跑；文件树会尝试读实际磁盘目录，
// 因此断言只覆盖不依赖 IO 结果的静态元素。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeidea/app/freeidea_app.dart';
import 'package:freeidea/src/rust/frb_generated.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());

  testWidgets('Boots and renders workbench chrome', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: FreeideaApp()));
    // 一帧渲染即可，避免被 file tree 的异步 loading 拖住 pumpAndSettle。
    await tester.pump();

    expect(find.text('File'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);
    expect(find.text('TERMINAL'), findsOneWidget);
    expect(find.text('master*'), findsOneWidget);
  });
}
