// 단어 시험지 만들기 시트(2026-12-09). 테스트로 띄운 적이 없었다(2026-12-20).
//
// 고른 조건으로 몇 문제·몇 장이 나오는지 아래 줄에 미리 적고, 맞는 단어가 없으면
// 만들기 단추를 끈다. 숫자가 어긋나면 인쇄해 보고서야 알게 된다.
//
// 실행: flutter test test/features/collection/word_test_maker_sheet_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_test_maker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, String language, String word, String meaning) =>
    MyWord(id: id, language: language, word: word, meaning: meaning);

Future<void> _pump(WidgetTester tester, List<MyWord> words,
    {String language = '영어',
    Map<String, WordReview> reviews = const {}}) async {
  tester.view.physicalSize = const Size(440, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: WordTestMakerSheet(
        words: words,
        // 새로 열 때마다 다른 창이다.
        key: UniqueKey(),
        reviews: reviews,
        initialLanguage: language,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _summary(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('word-test-summary'))).data!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final words = [
    _word('a', '영어', 'apple', '사과'),
    _word('b', '영어', 'book', '책'),
    _word('c', '영어', 'cup', '컵'),
    _word('d', '영어', 'desk', ''),
    _word('e', '일본어', '猫', '고양이'),
  ];

  testWidgets('고른 언어의 뜻 있는 단어만 세고, 문제 수는 단어 수를 넘지 않는다', (tester) async {
    await _pump(tester, words);

    expect(_summary(tester), '3문제 · 시험지 1장 + 정답 1장');
    expect(find.text('뜻이 비어 있는 단어 1개는 뺐어요'), findsOneWidget);
  });

  // 제목 아래의 한 줄, '어떤 단어로' 아래의 풀이, 정답지 스위치 아래의 한 줄이
  // 있었다. 제목·단추·맨 아래 줄이 이미 하는 말이라 뺐다(군더더기 덜기, 12-28).
  testWidgets('풀이 글이 없다', (tester) async {
    await _pump(tester, words);
    expect(find.textContaining('A4 시험지를 만들어'), findsNothing);
    expect(find.textContaining('고르지 않으면'), findsNothing);
    expect(find.textContaining('정답 페이지를 따로'), findsNothing);
  });

  // 단어가 셋인데도 언어 셋, 조건 여섯, 문제 수 다섯이 다 나와 있었다(12-29).
  testWidgets('단어가 몇 개 없으면 고를 것도 없다', (tester) async {
    await _pump(tester, [words[0], words[1], words[2]]);
    expect(find.text('언어'), findsNothing);
    expect(find.text('어떤 단어로'), findsNothing);
    expect(find.text('문제 수'), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(3), reason: '문제 유형만');
  });

  group('단어가 많을 때', () {
    final now = DateTime.now();
    // 스물다섯 가운데 다섯은 문장에서 건졌고, 셋은 다 익혔다. 오래전에 넣었다.
    final many = [
      for (var i = 0; i < 25; i++)
        MyWord(
            id: 'm$i',
            language: '영어',
            word: 'word$i',
            meaning: '뜻 $i',
            example: i < 5 ? 'word$i here' : '',
            sourceSentenceId: i < 5 ? 's$i' : '',
            addedAt: now.subtract(const Duration(days: 60))),
      words.last,
    ];
    final reviews = {
      for (var i = 0; i < 3; i++)
        'm$i': WordReview(step: 5, dueAt: now.add(const Duration(days: 9))),
    };

    testWidgets('골라도 그대로거나 하나도 없는 조건은 안 보인다', (tester) async {
      await _pump(tester, many, reviews: reviews);
      Finder filter(WordTestFilter f) => _key('word-test-filter-${f.name}');
      for (final f in WordTestFilter.values) {
        expect(
            filter(f),
            switch (f) {
              WordTestFilter.missed || WordTestFilter.recent => findsNothing,
              _ => findsOneWidget,
            },
            reason: f.name);
      }
      expect(_key('word-test-language-영어'), findsOneWidget);
      expect(_key('word-test-language-일본어'), findsOneWidget);
      expect(_key('word-test-language-중국어'), findsNothing);
    });

    testWidgets('문제 수는 단어보다 적은 것과 모두만 고르고, 조건을 걸면 모두의 수가 준다', (tester) async {
      await _pump(tester, many, reviews: reviews);
      bool on(String id) =>
          tester.widget<ChoiceChip>(_key('word-test-count-$id')).selected;
      expect(on('20'), isTrue);
      expect(find.text('모두 25'), findsOneWidget);
      expect(_key('word-test-count-30'), findsNothing);
      expect(_summary(tester), '20문제 · 시험지 1장 + 정답 1장');

      final title = tester.getTopLeft(find.text('단어 시험지 만들기'));
      await _tap(tester, _key('word-test-filter-fromSentence'));
      expect(find.text('모두 5'), findsOneWidget);
      expect(on('모두'), isTrue);
      expect(_key('word-test-count-10'), findsNothing);
      expect(_summary(tester), '5문제 · 시험지 1장 + 정답 1장');
      expect(tester.getTopLeft(find.text('단어 시험지 만들기')), title);
      await _tap(tester, _key('word-test-filter-due'));
      expect(find.text('모두 2'), findsOneWidget, reason: '둘 다 맞는 단어만');

      // 조건을 풀면 고른 문제 수로 돌아온다.
      await _tap(tester, _key('word-test-filter-due'));
      await _tap(tester, _key('word-test-filter-fromSentence'));
      expect(on('20'), isTrue);
    });

    testWidgets('유형·문제 수·정답지는 다음에도 그대로고, 조건은 남지 않는다', (tester) async {
      await _pump(tester, many, reviews: reviews);
      await _tap(tester, _key('word-test-direction-섞어서'));
      await _tap(tester, _key('word-test-count-10'));
      await _tap(tester, _key('word-test-answer-key'));
      await _tap(tester, _key('word-test-filter-fromSentence'));

      await _pump(tester, many, reviews: reviews);
      expect(
          tester.widget<ChoiceChip>(_key('word-test-direction-섞어서')).selected,
          isTrue);
      expect(_summary(tester), '10문제 · 시험지 1장');
      expect(
          tester
              .widget<FilterChip>(_key('word-test-filter-fromSentence'))
              .selected,
          isFalse);

      await _tap(tester, _key('word-test-count-모두'));
      await _pump(tester, many, reviews: reviews);
      expect(_summary(tester), '25문제 · 시험지 1장');
    });

    testWidgets('적어 둔 것이 망가졌으면 처음 값으로 연다', (tester) async {
      for (final broken in ['{', '[1]', '{"count":7,"direction":"x"}']) {
        SharedPreferences.setMockInitialValues(
            {WordTestOptionsStore.key: broken});
        await _pump(tester, many, reviews: reviews);
        expect(_summary(tester), '20문제 · 시험지 1장 + 정답 1장', reason: broken);
      }
    });
  });

  testWidgets('정답지를 끄면 정답 장수가 빠진다', (tester) async {
    await _pump(tester, words);
    await tester
        .ensureVisible(find.byKey(const ValueKey('word-test-answer-key')));
    await tester.tap(find.byKey(const ValueKey('word-test-answer-key')));
    await tester.pump();

    expect(_summary(tester), '3문제 · 시험지 1장');
  });

  testWidgets('맞는 단어가 없으면 그렇다고 적고 만들기 단추를 끈다', (tester) async {
    await _pump(tester, words, language: '중국어');

    expect(_summary(tester), '조건에 맞는 단어가 없어요');
    expect(
        find.byKey(const ValueKey('word-test-without-meaning')), findsNothing);
    for (final key in ['word-test-share', 'word-test-print']) {
      final button =
          tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      expect(button.onPressed, isNull, reason: key);
    }
  });

  group('PDF 보내기', () {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    late List<Map<Object?, Object?>> shared;
    late Directory temp;

    setUp(() {
      shared = [];
      temp = Directory.systemTemp.createTempSync('word_test_share');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(share, (call) async {
        shared.add(call.arguments as Map<Object?, Object?>);
        return '';
      });
      messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
    });
    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(share, null);
      messenger.setMockMethodCallHandler(paths, null);
      temp.deleteSync(recursive: true);
    });

    /// 시험지를 만드는 일은 진짜 시간이 든다.
    Future<void> work(WidgetTester tester) async {
      for (var i = 0; i < 40 && shared.isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
    }

    testWidgets('만든 파일을 공유 창에 넘기고, 아이패드에서 뜰 자리도 준다', (tester) async {
      await _pump(tester, words);
      await tester.tap(_key('word-test-share'));
      await tester.pump();
      // 컴퓨터가 바쁘면 PDF를 만드는 데 오래 걸린다. 공유 창이 뜰 때까지 기다린다.
      for (var i = 0; i < 20 && shared.isEmpty; i++) {
        await work(tester);
      }
      expect(shared, hasLength(1));
      expect((shared.single['paths'] as List).single, endsWith('.pdf'));
      expect(shared.single['originWidth'], greaterThan(0));
    });

    // 전에는 창을 내려도 끝까지 만들어, 다른 화면을 보는 중에 공유 창이 떴다.
    testWidgets('만드는 사이에 창을 내리면 공유 창을 띄우지 않는다', (tester) async {
      await _pump(tester, words);
      await tester.tap(_key('word-test-share'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await work(tester);
      expect(shared, isEmpty);
    });
  });
}
