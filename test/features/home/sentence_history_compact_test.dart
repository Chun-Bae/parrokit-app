// 홈 문장 기록의 좁은 자리(compact) 갈래(정리 잡 반복 773, 부정 빼기).
// 좁은 자리에서는 '시도 N회 · 성공률' 줄과 '따라 말해보면 좋은 문장'을 뺀다.
// 넓은 자리에서는 둘 다 둔다. 있던 테스트는 기록이 비어 있거나 '따라 말해보면
// 좋은 문장'의 후보가 없어서, 이 갈래를 뒤집어도 양쪽 다 안 보여 통과했다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/sentence_history_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _practiced = 'Hello there!';
const _listened = 'How was your day?';

String _id(String text) => MySentenceStore.idFor('영어', text);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    for (final text in [_practiced, _listened]) {
      await MySentenceStore.add('guest', language: '영어', text: text);
    }
  });

  Future<void> seed(WidgetTester tester) => tester.runAsync(() async {
        await SentenceActivityStore.incrementPractice('guest', _id(_practiced));
        // 세 번 듣고 따라 말하지 않은 문장 → '따라 말해보면 좋은 문장' 후보.
        for (var i = 0; i < 3; i++) {
          await SentenceActivityStore.incrementListen('guest', _id(_listened));
        }
        await PracticeLogStore.add(
            'guest',
            PracticeAttempt(
                at: DateTime.now(),
                sentenceId: _id(_practiced),
                success: true,
                durationMs: 4000));
      });

  Future<void> pump(WidgetTester tester, {required bool compact}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: 'guest', language: '영어', compact: compact)))));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  testWidgets('넓은 자리는 시도 줄과 따라 말해보면 좋은 문장을 둔다', (tester) async {
    await seed(tester);
    await pump(tester, compact: false);
    expect(find.textContaining('시도 1번'), findsOneWidget);
    expect(find.text('따라 말해보면 좋은 문장'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('좁은 자리는 둘 다 뺀다', (tester) async {
    await seed(tester);
    await pump(tester, compact: true);
    expect(find.textContaining('시도 1번'), findsNothing);
    expect(find.text('따라 말해보면 좋은 문장'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
