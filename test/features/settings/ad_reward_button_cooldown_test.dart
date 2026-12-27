// 광고 보고 패롯 받기 단추의 기다림 시간(반복 735).
//
// 단추는 남은 기다림(`_remaining`)이 있을 때만 기다림으로 그린다
// (`isCooldown = _remaining != null`). `==`로 바꿔도 통과했다 - 있던 테스트는
// 상태 고르기 함수만 봤다. 뒤집으면 **막 본 뒤에도 기다림 없이 다시 볼 수
// 있게 되고, 처음 열 때는 없는 남은 시간을 읽다 넘어진다.**
//
// 실행: flutter test test/features/settings/ad_reward_button_cooldown_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/sections/ad_reward_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: AdRewardButton(style: FilledButton.styleFrom())),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('본 적이 없으면 기다림 없이 광고를 기다린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('후 가능'), findsNothing);
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
  });

  testWidgets('1분 전에 봤으면 남은 2분을 세며 단추를 막는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'ad_reward_last_time': DateTime.now()
          .subtract(const Duration(minutes: 1))
          .millisecondsSinceEpoch,
    });
    await show(tester);

    expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
    expect(find.textContaining('후 가능'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byWidgetPredicate((w) => w is FilledButton))
            .onPressed,
        isNull);

    // 남은 시간이 끝나기 전에 화면을 내려 둔다(1초 알림을 멈춘다).
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 시계가 하루 빠를 때 광고를 보고 시계를 바로잡은 사람(손님 눈 목록 32 '즈2').
  testWidgets('마지막으로 본 때가 앞날이면 하루를 기다리게 하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'ad_reward_last_time':
          DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
    });
    await show(tester);

    expect(find.textContaining('후 가능'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
