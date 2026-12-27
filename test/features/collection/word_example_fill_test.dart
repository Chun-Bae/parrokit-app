// 낱말의 뜻과 예문을 자동으로 받아 넣는다(5차 467, 사용자 요청).
//
// 직접 더한 낱말에는 예문이 없어 쓰임을 볼 길이 없었다. 서버에 지금 들고
// 있는 예문을 함께 보내, 그것과 겹치지 않는 것만 받는다.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_example_fill.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAssist implements SentenceAssist {
  _FakeAssist({
    this.examples = const [],
    this.translation,
    this.pronunciation,
    this.limit,
    this.remaining,
    this.examplesRemaining,
    this.afterRefreshExamplesRemaining,
    this.afterRefreshMaxPerWord,
  });

  final int? limit;
  final int? remaining;

  /// 열릴 때 아는 값. null이면 아직 서버에 묻기 전이다.
  int? examplesRemaining;
  int? maxPerWord;

  /// refreshUsage가 돌고 나서 알게 되는 값.
  final int? afterRefreshExamplesRemaining;
  final int? afterRefreshMaxPerWord;

  final List<SuggestedExample> examples;
  final String? translation;
  final String? pronunciation;

  /// 마지막으로 서버에 보낸 값.
  List<String>? sentExisting;
  int? sentCount;
  String? sentWord;
  String? sentMeaning;

  @override
  int? get remainingToday => remaining;
  @override
  int? get dailyLimit => limit;

  @override
  int? get examplesRemainingToday => examplesRemaining;

  @override
  int? get exampleDailyLimit => null;

  @override
  int? get maxExamplesPerWord => maxPerWord;

  @override
  int? get exampleCredits => null;

  @override
  int? get assistCredits => null;

  /// refreshUsage를 몇 번 불렀나. 시트가 열릴 때 한 번 부르므로, 두 번째
  /// 부터 값을 알려 줘야 '열 때는 몰랐다가 눌러서 안다'를 흉내 낼 수 있다.
  int refreshCount = 0;

  @override
  Future<void> refreshUsage() async {
    refreshCount++;
    if (refreshCount < 2) return;
    if (afterRefreshExamplesRemaining != null) {
      examplesRemaining = afterRefreshExamplesRemaining;
    }
    if (afterRefreshMaxPerWord != null) maxPerWord = afterRefreshMaxPerWord;
  }

  @override
  Future<SentenceSuggestion> suggest({
    required String language,
    required String text,
  }) async =>
      const SentenceSuggestion();

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      const SentenceComplete();

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async {
    sentWord = word;
    sentMeaning = meaning;
    sentExisting = existingExamples;
    sentCount = count;
    return WordSuggestion(
      translation: translation,
      pronunciation: pronunciation,
      examples: examples,
    );
  }
}

Future<MyWord> _addWord({String? example}) async {
  await MyWordStore.add('guest',
      language: '영어', word: 'huge', example: example ?? '');
  return (await MyWordStore.loadFor('guest', '영어')).single;
}

Future<void> _openDetail(
  WidgetTester tester,
  MyWord word,
  SentenceAssist assist,
) async {
  // 고치기 시트 위에 '웹에서 찾기' 줄이 생겨(2026-12-03) 기본 600 높이에서는
  // 예문 단추가 화면 밖으로 밀린다. 시트는 구르지만 여기서는 넉넉히 둔다.
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: ElevatedButton(
          onPressed: () => showWordDetails(context,
              word: word, accountId: 'guest', assist: assist),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 예문 한도를 다 썼다고 서버가 거절하는 가짜(5차 517).
///
/// 서버는 뜻·발음 한도와 예문 한도를 모두 resource-exhausted로 돌려준다.
/// 어느 쪽인지 섞이면 멀쩡한 단추가 꺼지고 다 쓴 단추가 열린 채로 남는다.
class _ExampleQuotaAssist extends _FakeAssist {
  _ExampleQuotaAssist() : super(limit: 5, remaining: 5, examplesRemaining: 1) {
    maxPerWord = 3;
  }

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async {
    examplesRemaining = 0;
    throw const SentenceAssistQuotaExceeded(examples: true);
  }
}

/// refreshUsage가 끝나지 않고 매달려 있는 가짜. '횟수 확인 중' 상태를
/// 그대로 붙잡아 둔다.
///
/// 아무것도 모르는 채로 매달려 있어야 한다(5차 565). 아는 값이 있으면
/// 그 값으로 바로 열어 주는 것이 맞다 - 아래 '아는 값이 있으면' 테스트.
class _SlowAssist extends _FakeAssist {
  _SlowAssist({super.limit}) : super(remaining: null, examplesRemaining: null);

  final Completer<void> _gate = Completer<void>();

  void finish() => _gate.complete();

  @override
  Future<void> refreshUsage() => _gate.future;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('예문은 상한까지만 들어간다', () async {
    final word = await _addWord();
    for (var i = 0; i < examplesMaxCount + 3; i++) {
      await MyWordStore.addExample(
          'guest', word.id, WordExample(text: '예문 $i'));
    }
    final after = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(after.examples.length, examplesMaxCount);
  });

  testWidgets('고치기 창에서도 자동으로 채운다(5차 470)', (tester) async {
    final word = await _addWord();
    final assist = _FakeAssist(
      translation: '거대한',
      pronunciation: '휴지',
      examples: const [
        SuggestedExample(text: 'A huge wave.', translation: '큰 파도.')
      ],
    );

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    // 상세로 나가지 않고 이 창 안에서 받는다.
    await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('example-count-1')));
    await tester.pumpAndSettle();

    // 예문 단추이므로 예문만 들어간다. 뜻·발음은 위 단추가 맡는다.
    expect(find.text('A huge wave.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();

    final after = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(after.examples.single.text, 'A huge wave.');
  });

  testWidgets('고치기 창의 뜻·발음 단추는 예문을 만들지 않는다(5차 472)', (tester) async {
    final word = await _addWord();
    final assist = _FakeAssist(translation: '거대한', pronunciation: '휴지');

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
    await tester.pumpAndSettle();

    // 예문을 만들지 말라고 0을 보낸다.
    expect(assist.sentCount, 0);
    expect(find.text('거대한'), findsOneWidget);
    expect(find.text('휴지'), findsOneWidget);
  });

  // 사용자 요청(2026-12-02): 적어 둔 뜻으로 예문을 짓게 뜻도 보낸다. 뜻이 여럿인
  // 낱말이 흔한 뜻 하나로만 예문을 받던 것을 막는다.
  testWidgets('예문을 만들 때 적어 둔 뜻도 함께 보낸다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'run', meaning: '달리다; 운영하다');
    final word = (await MyWordStore.loadFor('guest', '영어')).single;
    final assist = _FakeAssist(
      examples: const [SuggestedExample(text: 'I run a shop.')],
    );

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('example-count-1')));
    await tester.pumpAndSettle();

    expect(assist.sentWord, 'run');
    expect(assist.sentMeaning, '달리다; 운영하다');
  });

  // 적는 중인 낱말의 앞뒤 빈칸(정리 잡 반복 891). 위 테스트는 저장된 낱말 그대로
  // 보내서 `_fillExamples`가 보내는 낱말의 `.trim()`을 빼도 통과했다 - 그러면
  // 낱말 칸에 빈칸이 붙어 있을 때 서버에 ' run '이 간다.
  // 예문을 하나도 못 받으면 알린다(정리 잡 반복 908). 빈 답을 받는 고치기 창 테스트가
  // 없어서 `suggestion.examples.isEmpty`를 뒤집어도 통과했다 - 그러면 못 받았을 때는
  // 조용하고, 잘 받았을 때 '받지 못했어요'가 뜬다.
  for (final (got, shows) in [
    (const <SuggestedExample>[], true),
    (const [SuggestedExample(text: 'I run a shop.')], false),
  ]) {
    testWidgets('고치기 창: 예문 ${got.length}개를 받으면 못 받았다는 말 ${shows ? '있음' : '없음'}',
        (tester) async {
      await MyWordStore.add('guest', language: '영어', word: 'run');
      final word = (await MyWordStore.loadFor('guest', '영어')).single;
      await _openDetail(tester, word, _FakeAssist(examples: got));
      await tester.tap(find.byKey(const ValueKey('edit-word')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('example-count-1')));
      await tester.pumpAndSettle();
      expect(find.text(exampleFillFailedNote),
          shows ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('예문을 만들 때 적는 중인 낱말의 앞뒤 빈칸을 떼고 보낸다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'run');
    final word = (await MyWordStore.loadFor('guest', '영어')).single;
    final assist = _FakeAssist(
      examples: const [SuggestedExample(text: 'I run a shop.')],
    );

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-word-input')), '  run  ');
    await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('example-count-1')));
    await tester.pumpAndSettle();

    expect(assist.sentWord, 'run');
  });

  testWidgets('직접 적어 둔 뜻은 덮지 않는다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'huge', meaning: '내가 적은 뜻');
    final word = (await MyWordStore.loadFor('guest', '영어')).single;
    final assist = _FakeAssist(translation: '서버가 준 뜻', pronunciation: '휴지');

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
    await tester.pumpAndSettle();

    // 상세 시트가 뒤에 남아 있어 같은 글이 둘 보인다.
    expect(find.text('내가 적은 뜻'), findsWidgets);
    expect(find.text('서버가 준 뜻'), findsNothing);
    // 비어 있던 발음만 찬다.
    expect(find.text('휴지'), findsOneWidget);
  });

  // 5차 472에는 두 단추 아래에 할 일을 따로 풀어 적었다. 2026-12-09 사용자
  // 요청으로 그 말('한 번만 채우면 돼요'·'겹치지 않는 예문을 받아요')을 뺐다.
  // 막힌 까닭만 적는다.
  test('단어 시트는 할 일을 풀어 적는 말을 띄우지 않는다(2026-12-09)', () {
    final edit = File(
            'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart')
        .readAsStringSync();
    expect(edit.contains('wordFillBasicsHint'), isFalse);
    expect(edit.contains('wordFillExamplesHint'), isFalse);
    final add = File(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
        .readAsStringSync();
    expect(add.contains('_fillHint(wordFillBasicsHint)'), isFalse);
    expect(add.contains('?? wordFillExamplesHint'), isFalse);
  });

  test('단추가 저마다 제 자리에 있다(5차 472, 556)', () {
    // 문장 추가와 같은 차례다 - 단어, 뜻, 발음, 그 다음 단추(5차 556).
    // 전에는 뜻·발음 단추가 단어 칸 바로 아래였다(472).
    final src = File(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
        .readAsStringSync();
    final word = src.indexOf("ValueKey('word-input')");
    final meaning = src.indexOf("ValueKey('word-meaning')");
    final pron = src.indexOf("ValueKey('word-pronunciation')");
    final basics = src.indexOf("ValueKey('fill-word-meaning')");
    final example = src.indexOf("ValueKey('word-example-" r"$index')");
    final fillExamples = src.indexOf("ValueKey('fill-word-examples')");
    // **여섯 자리를 다 찾았는지 먼저 본다**(정리 잡 반복 164). 전에는
    // `basics`만 확인해서, 사슬 맨 앞(`word`)이나 예문 칸(`example`)의 키
    // 이름이 바뀌면 `-1`이 되어 `-1 < 어떤 수`가 참이 되고 **조용히
    // 통과했다** - 실제로 걸어 봐서 알았다.
    expect(word, greaterThan(-1), reason: '단어 칸을 못 찾았다');
    expect(basics, greaterThan(-1), reason: '뜻·발음 단추를 못 찾았다');
    expect(meaning, greaterThan(-1), reason: '뜻 칸을 못 찾았다');
    expect(pron, greaterThan(-1), reason: '발음 칸을 못 찾았다');
    expect(example, greaterThan(-1), reason: '예문 칸을 못 찾았다');
    expect(fillExamples, greaterThan(-1), reason: '예문 단추를 못 찾았다');
    expect(word, lessThan(meaning), reason: '단어가 맨 위');
    expect(meaning, lessThan(pron), reason: '뜻 다음에 발음');
    expect(pron, lessThan(basics), reason: '단추는 세 칸 아래');
    expect(fillExamples, greaterThan(example), reason: '예문 단추는 예문 칸 뒤에 와야 한다');
  });

  test('보기만 하는 상세에는 채우기 단추가 없다(5차 472)', () {
    final src = File(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
        .readAsStringSync();
    // 상세 시트의 단추는 뺐다. 추가 시트의 것만 남는다.
    expect('ValueKey(\'fill-word-examples\')'.allMatches(src).length, 1);
  });

  test('오늘 다 썼는지 센다(5차 473)', () {
    expect(assistExhausted(used: 3, limit: 3), isTrue);
    expect(assistExhausted(used: 2, limit: 3), isFalse);
    // 모르면 막지 않는다. 서버가 막으면 그때 알린다.
    expect(assistExhausted(used: null, limit: 3), isFalse);
    expect(assistExhausted(used: 3, limit: null), isFalse);
  });

  test('다 썼다는 말을 한 곳에서 꺼내 쓴다(5차 473)', () {
    expect(assistQuotaExhaustedMessage, contains('내일'));
    for (final path in [
      'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart',
      'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart',
    ]) {
      final src = File(path)
          .readAsStringSync()
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      // 상수 선언 말고는 손으로 적힌 자리가 없어야 한다.
      final handWritten = "'오늘 자동 채우기를 모두 썼어요".allMatches(src).length;
      final declared = src.contains('const String assistQuotaExhaustedMessage');
      expect(handWritten, declared ? 1 : 0, reason: path);
    }
  });

  testWidgets('오늘 다 썼으면 단추를 막고 까닭을 미리 보여 준다(5차 473)', (tester) async {
    final word = await _addWord();
    // 뜻·발음 채우기는 다 썼지만 예문은 남았다. 두 한도는 다른 축이라
    // 예문 단추는 열려 있어야 한다.
    final assist = _FakeAssist(limit: 3, remaining: 0, examplesRemaining: 2);

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();

    // 눌러 보기 전에 까닭이 보인다.
    expect(find.text(assistQuotaExhaustedMessage), findsWidgets);
    final fill = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill')));
    expect(fill.onPressed, isNull);
    final examples = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill-examples')));
    expect(examples.onPressed, isNotNull);
  });

  testWidgets('오늘 예문을 다 만들었으면 예문 단추만 막는다', (tester) async {
    final word = await _addWord();
    final assist = _FakeAssist(limit: 3, remaining: 2, examplesRemaining: 0);

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();

    expect(find.text(exampleQuotaExhaustedText), findsOneWidget);
    final fill = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill')));
    expect(fill.onPressed, isNotNull);
    final examples = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill-examples')));
    expect(examples.onPressed, isNull);
  });

  // 한도 조회는 앱에 하나뿐이라 다른 화면이 받아 둔 값이 있다(5차 565).
  // 그걸 두고도 '횟수 확인 중…'에 묶어 두고 단추를 막았다. 서버가 쉬다
  // 깨면 15초씩 두 번 걸려서, 아는 값을 들고 30초를 기다렸다.
  testWidgets('아는 값이 있으면 기다리지 않는다', (tester) async {
    final word = await _addWord();
    final assist = _SlowAssist(limit: 3);

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pump();

    expect(find.text(assistUsageLoadingLabel), findsNothing);
    final fill = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill')));
    expect(fill.onPressed, isNotNull, reason: '아는 값이 있으면 열려 있어야 한다');
  });

  // 횟수를 묻는 동안에는 채우기 단추를 막는다(5차 515, 사용자 요청).
  // 전에는 '횟수 확인 중…'이 떠 있는데도 눌려서, 다 쓴 사람도 눌러 본
  // 뒤에야 막혔다는 걸 알았다.
  testWidgets('횟수 확인 중에는 뜻·발음 채우기를 막는다', (tester) async {
    final word = await _addWord();
    final assist = _SlowAssist();

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pump();

    final whileLoading = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill')));
    expect(whileLoading.onPressed, isNull, reason: '묻는 동안에는 막혀 있어야 한다');

    assist.finish();
    await tester.pumpAndSettle();

    final afterLoading = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-word-fill')));
    expect(afterLoading.onPressed, isNotNull, reason: '다 물으면 다시 열려야 한다');
  });

  // 열 때는 한도를 몰라 단추가 열려 있다. 눌러서 그제야 0인 걸 알면,
  // 까닭을 단추 아래에 한 번만 적어야 한다. 전에는 거기에 더해 시트 맨
  // 아래 알림줄에도 같은 문장을 넣어 두 번 나왔다(5차 513).
  testWidgets('눌러서 한도 소진을 알게 돼도 안내는 한 번만 나온다', (tester) async {
    final word = await _addWord();
    final assist = _FakeAssist(
      limit: 3,
      remaining: 2,
      afterRefreshExamplesRemaining: 0,
      afterRefreshMaxPerWord: 3,
    );

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
    await tester.pumpAndSettle();

    expect(find.text(exampleQuotaExhaustedText), findsOneWidget);
  });

  testWidgets('남았으면 단추를 막지 않는다(5차 473)', (tester) async {
    final word = await _addWord();
    final assist = _FakeAssist(limit: 3, remaining: 2);

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();

    for (final key in ['edit-word-fill', 'edit-word-fill-examples']) {
      final button =
          tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      expect(button.onPressed, isNotNull, reason: key);
    }
  });

  test('개수 고르기 창을 두 화면이 함께 쓴다(5차 474)', () {
    // 전에는 고치기 창에만 있어서, 추가 시트에서는 몇 개가 오는지도
    // 상한이 몇 개인지도 알 수 없었다.
    // 주석을 뺀다(정리 잡 반복 165) - 찾는 글자가 그 파일의 **주석에도** 있어서, 코드가 사라져도 주석 때문에 통과할 수 있었다.
    final sheet = File(
            'lib/features/collection/shell/presentation/widgets/example_count_sheet.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    // 상한은 서버가 단계별로 알려 주므로 상수가 아니라 maxPerWord로 받는다.
    // 모를 때는 숫자를 단언하지 않는다(5차 507).
    expect(sheet, contains('maxPerWord'), reason: '상한을 서버 값으로 받는다');
    expect(sheet, contains('개까지 둘 수 있어요'), reason: '상한을 적어 준다');

    for (final path in [
      'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart',
      'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart',
    ]) {
      expect(File(path).readAsStringSync(), contains('askExampleCount('),
          reason: path);
    }
  });

  test('상한은 서버와 같은 10개다', () {
    expect(examplesMaxCount, 10);
  });

  test('발음은 예전에 저장한 단어에 없어도 읽힌다', () {
    // 예전 형식에는 pronunciation 칸이 아예 없다(5차 468).
    final old = MyWord.fromJson({
      'id': 'en:huge',
      'language': '영어',
      'word': 'huge',
      'meaning': '거대한',
    });
    expect(old, isNotNull);
    expect(old!.pronunciation, '');

    final now = MyWord.fromJson({
      ...old.toJson(),
      'pronunciation': '휴지',
    });
    expect(now!.pronunciation, '휴지');
  });

  test('발음만 고쳐도 나머지는 그대로다', () async {
    await MyWordStore.add('guest',
        language: '영어',
        word: 'huge',
        meaning: '거대한',
        example: '예문',
        synonyms: const ['big']);
    final word = (await MyWordStore.loadFor('guest', '영어')).single;

    expect(
        await MyWordStore.setPronunciation('guest', word.id, ' 휴지 '), isTrue);
    final after = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(after.pronunciation, '휴지');
    expect(after.meaning, '거대한');
    expect(after.synonyms, ['big']);
    expect(after.examples.single.text, '예문');
  });

  testWidgets('예문 한도를 다 쓰면 예문 쪽 말을 적는다(5차 517)', (tester) async {
    final word = await _addWord();
    final assist = _ExampleQuotaAssist();

    await _openDetail(tester, word, assist);
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word-fill-examples')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('example-count-1')));
    await tester.pumpAndSettle();

    // 단추 바로 아래에만 적는다. 창 아래쪽에도 같은 말이 또 나왔다(너3, 12-27).
    final hint = tester
        .widget<Text>(find.byKey(const ValueKey('edit-word-examples-hint')));
    expect(hint.data, exampleQuotaExhaustedText, reason: '다 쓴 것은 예문 한도다');
    expect(find.text(exampleQuotaExhaustedText), findsOneWidget);
    expect(find.text(assistQuotaExhaustedMessage), findsNothing,
        reason: '뜻·발음 한도는 그대로 남아 있다');
  });
}
