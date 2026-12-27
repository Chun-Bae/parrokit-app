// 자동 채우기가 틀린 사람(손님 눈 목록 35 '이2', 12-26).
//
// 서버(functions/src/sentenceAssist.ts의 complete)는 적혀 있는 칸을 그대로 둔다.
// 전에는 앱이 방금 자동으로 채운 뜻·발음까지 '적혀 있는 것'으로 보내서, 다시
// 눌러도 틀린 뜻이 그대로 오고 하루 횟수만 줄었다. 아래 도우미가 그 서버처럼
// 군다.
//
// 실행: flutter test test/features/collection/auto_fill_wrong_answer_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/widgets/assist_fill_button.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 받은 칸은 그대로, 빈 칸은 몇 번째 답인지 적어 돌려준다.
class _ServerLike implements SentenceAssist {
  final calls = <List<String>>[];

  @override
  int? get dailyLimit => 3;
  @override
  int? get remainingToday => 3;

  @override
  Future<void> refreshUsage() async {}

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async {
    calls.add([text, translation, pronunciation]);
    final n = calls.length;
    return SentenceComplete(
      text: text.isEmpty ? '원문$n' : text,
      translation: translation.isEmpty ? '뜻$n' : translation,
      pronunciation: pronunciation.isEmpty ? '발음$n' : pronunciation,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _ServerLike assist;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    assist = _ServerLike();
  });

  group('문장 추가', () {
    late AddSentenceController c;
    setUp(() => c = AddSentenceController(language: '영어', assist: assist));
    tearDown(() => c.dispose());

    test('다시 누르면 자동으로 채운 값은 빼고 물어 새 답을 받는다', () async {
      c.text.text = 'Break a leg';
      await c.fill();
      await c.fill();
      expect(assist.calls, [
        ['Break a leg', '', ''],
        ['Break a leg', '', ''],
      ]);
      expect([c.translation.text, c.pronunciation.text], ['뜻2', '발음2']);
    });

    test('원문을 고치고 누르면 옛 문장의 뜻이 남지 않는다', () async {
      c.text.text = 'I like cats';
      await c.fill();
      c.text.text = 'I like dogs';
      await c.fill();
      expect(assist.calls.last, ['I like dogs', '', '']);
      expect(c.translation.text, '뜻2');
    });

    test('손으로 적은 칸을 지워 자동 값만 남았으면 그것으로 채운다', () async {
      c.translation.text = '사과';
      await c.fill();
      c.translation.clear();
      await c.fill();
      expect(assist.calls.last, ['원문1', '', '발음1']);
      expect([c.text.text, c.translation.text], ['원문1', '뜻2']);
    });

    testWidgets('자동으로 채운 뜻을 바로잡아도 잘못 적었다고 하지 않는다', (tester) async {
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => SubscriptionProvider(firestore: FakeFirebaseFirestore()),
        child: MaterialApp(
            home: AddSentenceScreen(language: '영어', assist: assist)),
      ));
      await tester.pump();
      await tester.enterText(
          find.byKey(const ValueKey('sentence-text')), 'Break a leg');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('auto-fill-now')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('auto-fill-message')), findsNothing);

      await tester.enterText(
          find.byKey(const ValueKey('sentence-translation')), '행운을 빌어');
      await tester.pump();
      expect(find.text(fillRivalSourcesMessage), findsNothing);
      expect(find.text(fillNothingLeftMessage), findsOneWidget);

      // 원문과 뜻을 적고 발음이 비었으면 전처럼 까닭을 적는다.
      await tester.enterText(
          find.byKey(const ValueKey('sentence-pronunciation')), '');
      await tester.pump();
      expect(find.text(fillRivalSourcesMessage), findsOneWidget);
    });
  });

  group('단어 추가', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AddWordSheet(accountId: 'a', language: '영어', assist: assist),
        ),
      ));
      await tester.pumpAndSettle();
    }

    final button = find.byKey(const ValueKey('fill-word-meaning'));
    bool on(WidgetTester tester) =>
        tester.widget<FilledButton>(button).onPressed != null;
    String read(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.enterText(find.byKey(ValueKey(key)), text);
      await tester.pumpAndSettle();
    }

    Future<void> fill(WidgetTester tester) async {
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('낱말을 고치면 옛 낱말의 뜻·발음을 다시 받을 수 있다', (tester) async {
      await open(tester);
      await type(tester, 'word-input', 'form');
      await fill(tester);
      expect(on(tester), isFalse, reason: '같은 낱말은 한 번이면 된다');

      await type(tester, 'word-input', 'from');
      expect(on(tester), isTrue);
      await fill(tester);
      expect(assist.calls.last, ['from', '', '']);
      expect(read(tester, 'word-meaning'), '뜻2');
      expect(read(tester, 'word-pronunciation'), '발음2');
      expect(on(tester), isFalse);
    });

    testWidgets('손으로 바로잡은 뜻은 낱말을 고쳐도 지우지 않는다', (tester) async {
      await open(tester);
      await type(tester, 'word-input', 'bank');
      await fill(tester);
      await type(tester, 'word-meaning', '둑');
      expect(on(tester), isFalse, reason: '뜻만 고쳤으면 다시 받을 것이 없다');

      await type(tester, 'word-input', 'banks');
      await fill(tester);
      expect(assist.calls.last, ['banks', '둑', '']);
      expect(read(tester, 'word-meaning'), '둑');
      expect(read(tester, 'word-pronunciation'), '발음2');
    });
  });

  testWidgets('화면 읽기가 단추 이름을 한 번만 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => assistFillButton(context,
              kind: AssistKind.meaning,
              label: fillBasicsLabel,
              onPressed: () {}),
        ),
      ),
    ));
    expect(
        tester.getSemantics(find.byType(FilledButton)).label, fillBasicsLabel);
    handle.dispose();
  });
}
