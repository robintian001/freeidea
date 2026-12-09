// 应用入口：只负责调用 bootstrap()。
//
// 所有实际装配（RustLib.init、ProviderScope、MaterialApp）都在
// lib/app/bootstrap.dart 与 lib/app/freeidea_app.dart 里。
import 'package:freeidea/app/bootstrap.dart';

void main() => bootstrap();
