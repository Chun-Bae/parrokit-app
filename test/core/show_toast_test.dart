// 토스트는 테마와 상관없이 떠야 한다(5차).
//
// margin은 floating일 때만 쓸 수 있는데 behavior를 테마에만 맡겨 두어서,
// 테마가 다른 화면에서는 SnackBar를 만들다 멈추고 아무것도 안 보였다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

void main() {
  // 두 문장짜리도 2.5초 만에 사라져 다 읽을 수 없었다(손님 눈 목록 38 '페2').
  test('긴 말은 더 오래 떠 있다', () {
    expect(toastDuration('저장했어요.').inMilliseconds, 2500);
    expect(toastDuration('가' * 20).inMilliseconds, 2500);
    expect(toastDuration('가' * 40).inMilliseconds, 4500);
    expect(toastDuration('가' * 200).inMilliseconds, 6000);
  });

  testWidgets('스낵바 테마가 없는 화면에서도 글이 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      // 일부러 앱 테마를 주지 않는다(기본은 floating이 아니다).
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showToast('테스트'),
            child: const Text('눌러'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('눌러'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.text('테스트'), findsOneWidget);
  });

  // 전에는 홈에서 레벨이 오르면 곧바로 온 '크래커 +3개'가 그 말을 덮었다
  // (손님 눈 목록 27 '소2', 12-26).
  testWidgets('잡아 둔 말은 다음 토스트가 지우지 않고, 사라진 뒤에 다음 것이 뜬다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: SizedBox()),
    ));
    Future<void> pass(int tenths) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final messenger = scaffoldMessengerKey.currentState!;
    holdToast(
        messenger,
        messenger.showSnackBar(const SnackBar(
            content: Text('레벨'), duration: Duration(seconds: 2))));
    await pass(4);
    showToast('크래커');
    await pass(12);
    expect(find.text('레벨'), findsOneWidget, reason: '아직 떠 있다');
    expect(find.text('크래커'), findsNothing);

    await pass(15);
    expect(find.text('레벨'), findsNothing);
    expect(find.text('크래커'), findsOneWidget);

    // 잡아 둔 것 둘이 잇달아 있으면 둘 다 보인 뒤에 다음 것이 뜬다.
    showToast('목표', hold: true);
    showToast('보따리', hold: true);
    showToast('셋째');
    await pass(10);
    expect(find.text('목표'), findsOneWidget);
    await pass(25);
    expect(find.text('보따리'), findsOneWidget);
    expect(find.text('셋째'), findsNothing);
    await pass(32);
    expect(find.text('셋째'), findsOneWidget);

    // 잡아 둔 것이 사라졌으니 이제는 전처럼 바로 갈아 끼운다.
    showToast('다음');
    await pass(6);
    expect(find.text('셋째'), findsNothing);
    expect(find.text('다음'), findsOneWidget);
    await pass(40);
  });
}
