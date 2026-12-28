// 문장 고치기 창에서도 빈 칸을 받아 채운다(5차 565, 사용자 요청).
//
// 전에는 고치는 창에 생성 단추가 아예 없어서, 발음만 비어 있는 문장을
// 채우려면 지우고 문장 추가로 다시 넣어야 했다. 그러면 연습 기록과
// 친밀도가 함께 사라진다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';

class _FakeAssist implements SentenceAssist {
  _FakeAssist({
    this.limit = 3,
    this.remaining = 3,
    this.reply = const SentenceComplete(
      text: 'What does this word mean?',
      translation: '이 단어는 무슨 뜻이에요?',
      pronunciation: '왓 더즈 디스 워드 민',
    ),
  });

  final int? limit;
  final int? remaining;

  /// 서버가 돌려줄 답.
  final SentenceComplete reply;

  /// 마지막으로 서버에 보낸 값.
  String? sentText;
  String? sentTranslation;
  String? sentPronunciation;

  @override
  int? get remainingToday => remaining;
  @override
  int? get dailyLimit => limit;
  @override
  int? get examplesRemainingToday => 10;
  @override
  int? get exampleDailyLimit => 10;
  @override
  int? get maxExamplesPerWord => 3;
  @override
  int? get exampleCredits => null;
  @override
  int? get assistCredits => null;

  @override
  Future<void> refreshUsage() async {}

  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      const SentenceSuggestion();

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async {
    sentText = text;
    sentTranslation = translation;
    sentPronunciation = pronunciation;
    return reply;
  }

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async =>
      const WordSuggestion();
}

DefaultConversationSentence _sentence({
  String text = 'What does this word mean?',
  String translation = '이 단어는 무슨 뜻이에요?',
  String pronunciation = '',
}) =>
    DefaultConversationSentence(
      id: 's1',
      language: '영어',
      text: text,
      translation: translation,
      pronunciation: pronunciation,
      topic: '일상',
    );

Future<void> _open(
  WidgetTester tester,
  DefaultConversationSentence sentence,
  SentenceAssist assist,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SentenceEditDialog(sentence: sentence, assist: assist),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('빈 발음을 받아 채운다', (tester) async {
    final assist = _FakeAssist();
    await _open(tester, _sentence(), assist);

    await tester.tap(find.byKey(const ValueKey('edit-sentence-fill')));
    await tester.pumpAndSettle();

    // 적혀 있는 것은 그대로 보내고, 빈 칸만 채운다.
    expect(assist.sentText, 'What does this word mean?');
    expect(assist.sentTranslation, '이 단어는 무슨 뜻이에요?');
    expect(assist.sentPronunciation, '');
    expect(find.text('왓 더즈 디스 워드 민'), findsOneWidget);
  });

  // 서버가 칸을 비워 보냈을 때(정리 잡 반복 855). 다른 테스트는 다 채운 답만
  // 받아서, `(filled.text ?? '').isNotEmpty`의 `''`을 `'x'`로 바꿔도 통과했다 -
  // 그러면 빈 답의 `filled.text!`에서 터져 아무 잘못이 없는데 '처리하지
  // 못했어요'가 뜬다.
  testWidgets('서버가 빈 답을 주면 칸을 비워 두고 잘못이라고 하지 않는다', (tester) async {
    String field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    // 채우기는 적힌 칸이 하나는 있어야 눌린다. 두 번에 나눠 세 칸을 다 비운다.
    for (final sentence in [
      _sentence(text: '', translation: '뜻만 있음'),
      _sentence(translation: ''),
    ]) {
      final assist = _FakeAssist(reply: const SentenceComplete());
      await _open(tester, sentence, assist);

      await tester.tap(find.byKey(const ValueKey('edit-sentence-fill')));
      await tester.pumpAndSettle();

      expect(assist.sentText, isNotNull, reason: '서버를 불렀다');
      expect(field('edit-sentence-text'), sentence.text);
      expect(field('edit-sentence-meaning'), sentence.translation);
      expect(field('edit-sentence-pron'), '');
      expect(
          find.byKey(const ValueKey('edit-sentence-fill-note')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // 칸의 앞뒤 빈칸(정리 잡 반복 880). 다른 테스트는 깨끗한 글만 넣어서, 빈 칸 판단·
  // 서버에 보내는 값·채울 칸 판단의 `.trim()`을 빼도 통과했다 - 그러면 빈칸만 든 칸을
  // '적힌 칸'으로 보아 채우기 단추가 꺼지거나 그 칸을 안 채우고, 서버에 빈칸 붙은 글을 보낸다.
  testWidgets('빈칸만 든 칸은 빈 칸으로 보고, 서버에는 뗀 글을 보낸다', (tester) async {
    String field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    Future<_FakeAssist> fillWith(DefaultConversationSentence sentence) async {
      final assist = _FakeAssist(
          reply: const SentenceComplete(
              text: 'Hello', translation: '안녕', pronunciation: '헬로'));
      await _open(tester, sentence, assist);
      await tester.tap(find.byKey(const ValueKey('edit-sentence-fill')));
      await tester.pumpAndSettle();
      return assist;
    }

    // 발음만 빈칸: 보낼 때 원문·뜻은 떼고, 발음 칸을 채운다.
    var assist = await fillWith(
        _sentence(text: '  Hi  ', translation: '  뜻  ', pronunciation: '   '));
    expect([assist.sentText, assist.sentTranslation, assist.sentPronunciation],
        ['Hi', '뜻', '']);
    expect(field('edit-sentence-pron'), '헬로');
    await tester.pumpWidget(const SizedBox());

    // 원문만 빈칸: 원문 칸을 채운다.
    assist = await fillWith(
        _sentence(text: '   ', translation: '뜻', pronunciation: 'p'));
    expect(assist.sentText, '');
    expect(field('edit-sentence-text'), 'Hello');
    await tester.pumpWidget(const SizedBox());

    // 뜻만 빈칸: 단추가 켜져 뜻 칸을 채운다.
    assist = await fillWith(
        _sentence(text: 'Hi', translation: '   ', pronunciation: 'p'));
    expect(assist.sentTranslation, '');
    expect(field('edit-sentence-meaning'), '안녕');
  });

  // 저장하면 돌려주는 값(정리 잡 반복 886). 다른 테스트는 채우기만 봐서 `_submit`이
  // 돌려주는 원문·발음·뜻의 `.trim()`을 빼도 통과했다 - 그러면 고친 문장에 빈칸이
  // 붙은 채 저장된다.
  testWidgets('저장하면 앞뒤 빈칸을 뗀 원문·발음·뜻을 돌려준다', (tester) async {
    ({
      String text,
      String language,
      String pronunciation,
      String translation,
      String topic
    })? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await showDialog(
              context: context,
              builder: (_) => SentenceEditDialog(
                  sentence: _sentence(), assist: _FakeAssist()),
            );
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), '  New text  ');
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-pron')), ' 뉴 ');
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-meaning')), ' 새 글 ');
    await tester.tap(find.byKey(const ValueKey('save-sentence-edit')));
    await tester.pumpAndSettle();

    expect([result!.text, result!.pronunciation, result!.translation],
        ['New text', '뉴', '새 글']);
  });

  // 오타를 고치러 온 사람에게 꺼진 단추와 까닭 한 줄이 늘 보였다(12-29 아이폰).
  testWidgets('칸이 다 차 있으면 채우기 단추가 없고, 비우면 나타나 그대로 남는다', (tester) async {
    await _open(tester, _sentence(pronunciation: '내가 적은 발음'), _FakeAssist());
    final fill = find.byKey(const ValueKey('edit-sentence-fill'));
    final usage = find.byKey(const ValueKey('edit-sentence-usage'));
    final hint = find.byKey(const ValueKey('edit-sentence-fill-hint'));
    expect(fill, findsNothing);
    expect(usage, findsNothing);
    expect(hint, findsNothing);

    final pron = find.byKey(const ValueKey('edit-sentence-pron'));
    await tester.enterText(pron, '');
    await tester.pumpAndSettle();
    expect(usage, findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(fill).onPressed, isNotNull);

    // 다시 적어도 사라지지 않는다. 사라지면 적던 칸이 움직인다.
    await tester.enterText(pron, '왓');
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(fill).onPressed, isNull,
        reason: '빈 칸이 없으면 부를 까닭이 없다');
    expect(tester.widget<Text>(hint).data, sentenceEditFillDoneHint);
  });

  // 한도를 다 썼으면 눌러도 거절당한다. 누르기 전에 막고 까닭을 적는다.
  testWidgets('다 썼으면 막는다', (tester) async {
    final assist = _FakeAssist(limit: 3, remaining: 0);
    await _open(tester, _sentence(), assist);

    final fill = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('edit-sentence-fill')));
    expect(fill.onPressed, isNull);
  });

  testWidgets('남은 횟수를 머리에 적는다', (tester) async {
    await _open(tester, _sentence(), _FakeAssist());

    expect(find.byKey(const ValueKey('edit-sentence-usage')), findsOneWidget);
  });

  // 채우기 단추 아래 안내(정리 잡 반복 777, 부정 빼기). 누를 수 있으면 적지 않고,
  // 세 칸이 다 비면 무엇을 적으면 되는지 적는다. 전에는 두 칸이 차 있어도
  // '하나만 적어도 돼요'라고 했다(12-29).
  testWidgets('채울 수 있으면 안내가 없고, 다 비면 하나만 적으면 된다고 적는다', (tester) async {
    await _open(tester, _sentence(), _FakeAssist());
    final hint = find.byKey(const ValueKey('edit-sentence-fill-hint'));
    expect(hint, findsNothing);

    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), '');
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-meaning')), '');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(hint).data, fillNeedsAnyFieldHint);
  });

  // 고치기 창의 문장 칸은 자판에 줄바꿈 글쇠가 있다(손님 눈 목록 3 '러', 12-24).
  // 줄바꿈이 든 채 저장하면 목록에서 문장이 두 줄로 끊겨 보였다.
  testWidgets('문장·뜻 칸에 들어온 줄바꿈은 그 자리에서 잇는다', (tester) async {
    await _open(tester, _sentence(), _FakeAssist());
    String field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), 'Line one\nline two');
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-meaning')), '첫 줄\n둘째 줄');
    await tester.pump();

    expect(field('edit-sentence-text'), 'Line one line two');
    expect(field('edit-sentence-meaning'), '첫 줄 둘째 줄');
    await tester.pumpWidget(const SizedBox());
  });
}
