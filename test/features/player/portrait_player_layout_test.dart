// 플레이어 세로 배치 — 짧은 창(안드로이드 점검 66번·79번, 12-21).
//
// 분할 화면처럼 세로로 짧은 창에선 영상·조작 줄만으로 높이가 차서 구간 목록
// 칸이 0이 되고 조작 줄 아래가 잘렸는데 밀 수도 없었다. 짧으면 화면 전체를
// 밀게 하고 목록은 정한 높이로 둔다. 보통 높이는 그대로 목록이 남은 높이를 쓴다.
//
// 실행: flutter test test/features/player/portrait_player_layout_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/portrait_player_layout.dart';

void main() {
  Future<void> pump(WidgetTester tester, double height) async {
    tester.view.physicalSize = Size(400, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PortraitPlayerLayout(
          // 영상(225)+타임라인·조작 줄(200) — 짧은 창에서 이것만으로 거의 찬다.
          top: const [
            SizedBox(key: ValueKey('video'), height: 225),
            SizedBox(key: ValueKey('controls'), height: 200),
          ],
          list: ListView(
            key: const ValueKey('list'),
            children: const [Text('구간 #1')],
          ),
        ),
      ),
    ));
  }

  testWidgets('보통 높이면 목록이 남은 높이를 다 쓴다', (tester) async {
    await pump(tester, 900);
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('list'))).height,
        900 - 225 - 200);
  });

  testWidgets('짧은 창이면 넘치지 않고, 밀면 목록까지 나온다', (tester) async {
    await pump(tester, 450);
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('list'))).height,
        portraitPlayerShortListHeight);

    // 처음엔 목록이 창 아래로 밀려 있다.
    expect(tester.getTopLeft(find.text('구간 #1')).dy, greaterThan(400));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('구간 #1')).dy, lessThan(450));
  });
}
