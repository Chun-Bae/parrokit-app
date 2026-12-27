// 문장 추가 창의 채우기 단추 글과 안내 줄 색(반복 719).
//
// `==`↔`!=`를 바꿔도 통과한 두 자리:
// - 채우기가 실패했을 때만 단추를 '다시 생성'으로 바꾼다
//   (`status == AssistStatus.failed`). 뒤집으면 처음부터 '다시 생성'이다
// - 안내 줄의 빨강은 '다 썼어요'에만 쓴다(`note == assistQuotaExhaustedMessage`).
//   뒤집으면 실패 안내가 빨갛고 '다 썼어요'는 흐리다
//
// 실행: flutter test test/features/home/add_sentence_fill_status_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/assist_error_note.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';

/// 채우기를 부르면 넘어지는 도우미. 횟수는 [remaining]만큼 남았다.
class _FailingAssist implements SentenceAssist {
  _FailingAssist(this.remaining, {this.error});

  final int remaining;
  final Object? error;

  @override
  int? get dailyLimit => 3;
  @override
  int? get remainingToday => remaining;
  @override
  int? get assistCredits => null;

  @override
  Future<void> refreshUsage() async {}

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      throw error ?? StateError('넘어짐');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> open(WidgetTester tester, SentenceAssist assist) async {
    await tester.pumpWidget(ChangeNotifierProvider<SubscriptionProvider>.value(
      value: SubscriptionProvider(firestore: FakeFirebaseFirestore()),
      child:
          MaterialApp(home: AddSentenceScreen(language: '영어', assist: assist)),
    ));
    await tester.pumpAndSettle();
  }

  Color? messageColor(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('auto-fill-message')))
      .style
      ?.color;

  ColorScheme scheme(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(AddSentenceScreen))).colorScheme;

  // 80자가 넘는 문장은 앞부분만 보고 뜻을 지어 왔다(손님 눈 목록 31 '그2').
  testWidgets('글이 길면 까닭을 적고, 줄이면 그 말이 사라진다', (tester) async {
    await open(
        tester, _FailingAssist(3, error: const SentenceAssistTooLong(80)));
    final field = find.byKey(const ValueKey('sentence-text'));
    await tester.enterText(field, 'a' * 90);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('auto-fill-now')));
    await tester.pumpAndSettle();
    expect(find.text(assistTooLongMessage(80)), findsOneWidget);
    await tester.enterText(field, 'a' * 70);
    await tester.pump();
    expect(find.text(assistTooLongMessage(80)), findsNothing);
  });

  testWidgets('채우기가 실패해야 단추가 다시 생성이 되고, 실패 안내는 흐린 색이다', (tester) async {
    await open(tester, _FailingAssist(3));
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'Hello');
    await tester.pump();

    expect(find.text(fillBasicsLabel), findsOneWidget);
    expect(find.text('다시 생성'), findsNothing);

    await tester.tap(find.text(fillBasicsLabel));
    await tester.pumpAndSettle();

    expect(find.text('다시 생성'), findsOneWidget);
    expect(find.text('자동으로 채우지 못했어요. 횟수는 줄지 않았어요.'), findsOneWidget);
    expect(messageColor(tester), scheme(tester).onSurfaceVariant);
  });

  testWidgets('다 썼으면 안내를 빨갛게 적는다', (tester) async {
    await open(tester, _FailingAssist(0));

    expect(find.text(assistQuotaExhaustedMessage), findsOneWidget);
    expect(messageColor(tester), scheme(tester).error);
  });
}
