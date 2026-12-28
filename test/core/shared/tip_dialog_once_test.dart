// 이용 안내 창이 저절로는 처음 한 번만 뜨는지(정리 잡 반복 514).
//
// 안내 글은 `tip_dialog_test`가 본다. 남은 것: 홈이 부르는 자동 열기는 설치 뒤
// 처음 한 번만 띄우고 그 사실을 적는다. 전에는 '오늘 하루 보지 않기'를 누르기
// 전까지 홈 탭에 올 때마다 떠서 화면을 막았다. '확인'으로 닫힌다.
//
// 실행: flutter test test/core/shared/tip_dialog_once_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/tip_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showTipDialog(context),
          child: const Text('열기'),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
  }

  Finder dialog() => find.text('이용 안내');

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
  }

  testWidgets('자동 열기는 처음 한 번만 띄우고, 확인으로 닫힌다', (tester) async {
    expect(await tester.runAsync(shouldShowTip), isTrue);
    await open(tester);
    expect(dialog(), findsOneWidget);
    expect(await tester.runAsync(shouldShowTip), isFalse, reason: '띄웠다고 적는다');
    await close(tester);
    expect(dialog(), findsNothing);

    await open(tester);
    expect(dialog(), findsNothing, reason: '두 번째부터는 저절로 안 뜬다');
  });

  testWidgets('창 바깥을 눌러도 닫힌다', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
  });
}
