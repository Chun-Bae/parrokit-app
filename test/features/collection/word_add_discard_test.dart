// 단어 추가 창을 적은 채 닫을 때(안드로이드 점검 62번, 12-21)와, 적다가 다른 앱에
// 간 사이 앱이 꺼졌을 때(손님 눈 목록 22 '사2', 12-25).
//
// 문장 추가 창은 '쓰던 내용을 버릴까요?'를 묻는데 단어 추가 창은 뒤로 한 번에
// 적은 단어·뜻이 사라졌다. 이제 같은 확인(DraftPopScope)을 쓴다. 문장 상세에서
// 열어 미리 들어간 단어·예문은 적은 것으로 치지 않는다.
//
// 실행: flutter test test/features/collection/word_add_discard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

const _ask = '쓰던 내용을 버릴까요?';

Future<void> _open(WidgetTester tester,
    {String initialWord = '',
    String example = '',
    String source = '',
    String language = '영어'}) async {
  tester.view.physicalSize = const Size(440, 956);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showModalBottomSheet<WordAddResult>(
              context: context,
              isScrollControlled: true,
              builder: (_) => AddWordSheet(
                accountId: 'guest',
                language: language,
                initialWord: initialWord,
                example: example,
                sourceSentenceId: source,
                assist: FakeAssist(),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 안드로이드 뒤로.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  testWidgets('아무것도 안 적었으면 묻지 않고 닫힌다', (tester) async {
    await _open(tester);
    await _back(tester);
    expect(find.text(_ask), findsNothing);
    expect(find.byType(AddWordSheet), findsNothing);
  });

  testWidgets('뜻을 적었으면 묻고, 계속 쓰기면 남고 버리기면 닫힌다', (tester) async {
    await _open(tester);
    await tester.enterText(find.byKey(const ValueKey('word-meaning')), '고양이');
    await tester.pump();

    await _back(tester);
    expect(find.text(_ask), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.byType(AddWordSheet), findsOneWidget);

    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.byType(AddWordSheet), findsNothing);
  });

  testWidgets('문장 상세에서 미리 넣어 준 단어·예문만 있으면 묻지 않는다', (tester) async {
    await _open(tester, initialWord: 'nuance', example: 'A subtle nuance.');
    await _back(tester);
    expect(find.text(_ask), findsNothing);
    expect(find.byType(AddWordSheet), findsNothing);
  });

  group('적다가 앱이 꺼지면', () {
    /// 앱이 뒤로 간 뒤 시스템이 닫은 꼴. 그때까지 적힌 것만 남긴다.
    Future<void> die(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      final prefs = await SharedPreferences.getInstance();
      final left = {for (final key in prefs.getKeys()) key: prefs.get(key)!};
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      SharedPreferences.setMockInitialValues(left);
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.enterText(find.byKey(ValueKey(key)), text);
      await tester.pump();
    }

    String text(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    Future<List<String>> kept() async => (await SharedPreferences.getInstance())
        .getKeys()
        .where((key) => key.startsWith('write_draft.'))
        .toList();

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('save-word')));
      await tester.pumpAndSettle();
    }

    testWidgets('다시 열 때 적던 칸이 돌아오고, 저장하면 다시 나오지 않는다', (tester) async {
      await _open(tester);
      await type(tester, 'word-meaning', '초안');
      await type(tester, 'word-example-0', 'The final draft.');
      await type(tester, 'word-example-meaning-0', '최종 원고');
      await die(tester);

      await _open(tester);
      expect(text(tester, 'word-meaning'), '초안');
      expect(text(tester, 'word-example-0'), 'The final draft.');
      expect(text(tester, 'word-example-meaning-0'), '최종 원고');
      await type(tester, 'word-input', 'draft');
      await save(tester);
      expect(find.byType(AddWordSheet), findsNothing);
      expect((await MyWordStore.load('guest')).single.meaning, '초안');
      expect(await kept(), isEmpty);
    });

    testWidgets('버리면 다시 나오지 않고, 다른 언어 창에는 채우지 않는다', (tester) async {
      await _open(tester);
      await type(tester, 'word-meaning', '초안');
      await die(tester);
      await _open(tester, language: '일본어');
      expect(text(tester, 'word-meaning'), '');
      await _back(tester);
      await _open(tester);
      expect(text(tester, 'word-meaning'), '초안');
      await _back(tester);
      await tester.tap(find.byKey(const ValueKey('draft-discard')));
      await tester.pumpAndSettle();
      expect(await kept(), isEmpty);
    });

    testWidgets('문장에서 연 창: 같은 단어로 다시 열면 돌아온다', (tester) async {
      Future<void> open(String word) => _open(tester,
          initialWord: word, example: 'A subtle nuance.', source: 's1');
      await open('nuance');
      await type(tester, 'word-meaning', '미묘한 차이');
      await die(tester);
      await open('nuance');
      expect(text(tester, 'word-meaning'), '미묘한 차이');
      await die(tester);
      await open('subtle');
      expect(text(tester, 'word-meaning'), '');
    });

    testWidgets('문장에서 연 창: 그냥 단어 추가로 열어도 돌아오고 문장과 이어져 있다', (tester) async {
      await _open(tester,
          initialWord: 'nuance', example: 'A subtle nuance.', source: 's1');
      await type(tester, 'word-meaning', '미묘한 차이');
      await die(tester);
      await _open(tester);
      expect(text(tester, 'word-input'), 'nuance');
      await save(tester);
      final word = (await MyWordStore.load('guest')).single;
      expect(word.meaning, '미묘한 차이');
      expect(word.examples.single.sourceSentenceId, 's1');
      expect(await kept(), isEmpty);
    });

    testWidgets('불러와 고치던 단어는 그 단어를 고친다(같은 단어가 하나 더 안 생긴다)', (tester) async {
      await MyWordStore.add('guest',
          language: '영어', word: 'draft', meaning: '초안');
      await _open(tester);
      await type(tester, 'word-input', 'draft');
      await tester.tap(find.byKey(const ValueKey('word-meaning')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('load-existing-word-ok')));
      await tester.pumpAndSettle();
      await type(tester, 'word-meaning', '원고');
      await die(tester);

      await _open(tester);
      expect(text(tester, 'word-meaning'), '원고');
      await save(tester);
      expect(find.byType(AddWordSheet), findsNothing);
      expect((await MyWordStore.load('guest')).single.meaning, '원고');
    });
  });
}
