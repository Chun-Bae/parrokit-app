// 이미 있는 단어를 모르고 다시 적을 때(2026-12-08, 사용자 요청).
// - 단어 칸을 떠나면 '이미 있는 단어예요. 불러오시겠어요?'를 묻는다.
//   불러오면 저장된 뜻·발음·예문이 칸에 차고, 저장하면 그 단어를 고친다.
// - 불러오지 않고 저장을 누르면 '정말 새로 저장하겠어요?'를 묻는다.
//   새로 저장을 고르면 같은 단어가 하나 더 생긴다.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

Future<void> _openAddSheet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(440, 956);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              final result = await showModalBottomSheet<WordAddResult>(
                context: context,
                isScrollControlled: true,
                builder: (_) => AddWordSheet(
                    accountId: 'guest', language: '영어', assist: FakeAssist()),
              );
              if (result != null && context.mounted) {
                showWordAddResult(context, result);
              }
            },
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 단어를 적고 뜻 칸으로 옮겨 단어 칸을 떠난다.
Future<void> _typeWordAndLeave(WidgetTester tester, String word) async {
  await tester.enterText(find.byKey(const ValueKey('word-input')), word);
  await tester.tap(find.byKey(const ValueKey('word-meaning')));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  final save = find.byKey(const ValueKey('save-word'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  Future<MyWord> saved() async {
    await MyWordStore.add('guest',
        language: '영어',
        word: 'nuance',
        meaning: '미묘한 차이',
        examples: const [
          WordExample(
              text: 'A subtle nuance.',
              translation: '미묘한 차이.',
              sourceSentenceId: 's1'),
        ]);
    return (await MyWordStore.load('guest')).single;
  }

  testWidgets('여러 줄로 붙여 넣은 뜻은 쉼표로 이어 담는다', (tester) async {
    await _openAddSheet(tester);
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'leave');
    await tester.enterText(
        find.byKey(const ValueKey('word-meaning')), '1. 떠나다\n2. 출발하다\n');
    await _save(tester);
    final words = await MyWordStore.load('guest');
    expect(words.singleWhere((word) => word.word == 'leave').meaning,
        '1. 떠나다, 2. 출발하다');
  });

  testWidgets('단어 칸을 떠나면 불러올지 묻고, 불러오면 그 단어를 고쳐 저장한다', (tester) async {
    final before = await saved();
    await _openAddSheet(tester);

    await _typeWordAndLeave(tester, ' Nuance ');
    expect(find.byKey(const ValueKey('load-existing-word')), findsOneWidget);
    expect(find.text('이미 있는 단어예요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('load-existing-word-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-loaded-note')), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('word-meaning')))
            .controller!
            .text,
        '미묘한 차이');
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('word-example-0')))
            .controller!
            .text,
        'A subtle nuance.');

    await tester.enterText(
        find.byKey(const ValueKey('word-pronunciation')), '뉘앙스');
    await _save(tester);

    // 새로 넣지 않고 같은 id를 고쳤다 - 복습 기록이 그 id에 붙어 있다.
    final words = await MyWordStore.load('guest');
    expect(words, hasLength(1));
    expect(words.single.id, before.id);
    expect(words.single.pronunciation, '뉘앙스');
    expect(words.single.meaning, '미묘한 차이');
    expect(words.single.examples.single.sourceSentenceId, 's1',
        reason: '불러온 예문의 문장 연결을 지키지 않으면 문장에서 단어가 떨어진다');
    expect(find.byKey(const ValueKey('save-duplicate-word')), findsNothing);
    expect(find.text('저장해 둔 단어를 고쳤어요.'), findsOneWidget);
  });

  testWidgets('불러오지 않고 저장하면 정말 새로 저장할지 묻고, 고르면 하나 더 생긴다', (tester) async {
    await saved();
    await _openAddSheet(tester);

    await _typeWordAndLeave(tester, 'nuance');
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-loaded-note')), findsNothing);

    // 같은 낱말로 칸을 다시 들락거려도 또 묻지 않는다.
    await tester.tap(find.byKey(const ValueKey('word-input')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('word-meaning')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('load-existing-word')), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('word-meaning')), '뉘앙스');
    await _save(tester);
    expect(find.byKey(const ValueKey('save-duplicate-word')), findsOneWidget);
    expect(find.text('정말 새로 저장하겠어요?\n같은 단어가 하나 더 생겨요.'), findsOneWidget);

    // 취소하면 저장하지 않고 시트에 남는다.
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(await MyWordStore.load('guest'), hasLength(1));
    expect(find.byKey(const ValueKey('word-input')), findsOneWidget);

    await _save(tester);
    await tester.tap(find.byKey(const ValueKey('save-duplicate-word-ok')));
    await tester.pumpAndSettle();

    final words = await MyWordStore.load('guest');
    expect(words.map((w) => w.word), ['nuance', 'nuance']);
    expect(words.map((w) => w.id).toSet(), hasLength(2),
        reason: '같은 id면 복습 기록이 두 단어에 섞인다');
    expect(words.last.meaning, '뉘앙스');
    expect(find.text('단어를 저장했어요.'), findsOneWidget);
  });

  // '웹에서 찾기'를 누르면 단어 칸을 떠나며 묻는 일이 돌고, 그 답이 오기 전에
  // 웹 화면이 올라가 그 위로 창이 떴다(안드로이드 점검 113번, 12-21).
  testWidgets('다른 화면이 위에 올라간 사이엔 묻지 않고, 돌아와 칸을 떠나면 묻는다', (tester) async {
    await saved();
    await _openAddSheet(tester);
    await tester.tap(find.byKey(const ValueKey('word-input')));
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    final ctx = tester.element(find.byKey(const ValueKey('word-input')));
    unawaited(Navigator.of(ctx, rootNavigator: true).push(
        MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('웹 화면')))));
    await tester.pumpAndSettle();
    expect(find.text('웹 화면'), findsOneWidget);
    expect(find.byKey(const ValueKey('load-existing-word')), findsNothing);

    Navigator.of(tester.element(find.text('웹 화면'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-input')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-meaning')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('load-existing-word')), findsOneWidget);
  });

  testWidgets('없는 단어는 묻지 않고 바로 저장한다', (tester) async {
    await saved();
    await _openAddSheet(tester);

    await _typeWordAndLeave(tester, 'nuanced');
    expect(find.byKey(const ValueKey('load-existing-word')), findsNothing);

    await _save(tester);
    expect(find.byKey(const ValueKey('save-duplicate-word')), findsNothing);
    expect((await MyWordStore.load('guest')).map((w) => w.word),
        ['nuance', 'nuanced']);
  });

  group('저장소', () {
    test('findSame은 같은 언어의 같은 낱말만 찾는다(대소문자·빈칸 무시)', () async {
      await MyWordStore.add('guest', language: '영어', word: 'Run');
      await MyWordStore.add('guest', language: '일본어', word: 'run');

      expect(
          (await MyWordStore.findSame('guest', language: '영어', word: ' run '))
              ?.language,
          '영어');
      expect(await MyWordStore.findSame('guest', language: '영어', word: 'runs'),
          isNull,
          reason: '어형만 다른 것은 같은 단어가 아니다');
      expect(await MyWordStore.findSame('guest', language: '스페인어', word: 'run'),
          isNull);
      expect(await MyWordStore.findSame('guest', language: '영어', word: '  '),
          isNull);
    });

    test('allowDuplicate일 때만 같은 단어를 하나 더 넣는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'run');
      expect(await MyWordStore.add('guest', language: '영어', word: 'RUN'),
          WordAddResult.duplicate);
      expect(
          await MyWordStore.add('guest',
              language: '영어', word: 'RUN', allowDuplicate: true),
          WordAddResult.added);
      expect(await MyWordStore.load('guest'), hasLength(2));
    });
  });
}
