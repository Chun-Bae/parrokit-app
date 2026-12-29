// 아이패드에서 창을 줄였을 때 뜨는 창 단추를 피한다(ios/Runner/AppDelegate.swift).
//
// 실행: flutter test test/core/app/window_controls_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // 창을 줄인 아이패드의 창 단추(점 세 개)가 뒤로·닫기 단추를 덮어, 누르면 앱
  // 창이 닫혔다(12-29). 그 높이만큼 내리는 뷰 컨트롤러를 스토리보드가 쓴다.
  // 이름이 어긋나면 iOS는 조용히 다른 것으로 켠다.
  test('스토리보드가 창 단추를 피하는 뷰 컨트롤러를 쓴다', () {
    final board =
        File('ios/Runner/Base.lproj/Main.storyboard').readAsStringSync();
    final name = RegExp(r'<viewController [^>]*customClass="(\w+)"[^>]*'
            r'customModuleProvider="target"')
        .firstMatch(board)
        ?.group(1);
    expect(name, isNotNull);
    expect(File('ios/Runner/AppDelegate.swift').readAsStringSync(),
        contains('final class $name: FlutterViewController'));
  });
}
