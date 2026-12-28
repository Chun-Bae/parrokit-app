import 'dart:convert';
import 'dart:math';

import 'package:parrokit/core/shared/utils/file_time_stamp.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'my_word_store.dart';
import 'word_review_store.dart';

/// 단어 시험지(2026-12-09, 사용자 요청: "모은 단어로 A4 시험지를 만들어 출력").
///
/// 이 파일은 그리기 전의 일만 한다 - 단어 거르기, 고르기·섞기, 문제 만들기,
/// 페이지 나누기, 어떤 글꼴이 더 필요한지 정하기. PDF로 그리는 일은
/// `word_test_pdf.dart`가 맡는다.

/// 시험지에 넣을 단어를 거르는 조건.
///
/// 여러 개를 함께 고를 수 있고, 고른 것을 **모두** 만족하는 단어만 남는다
/// (사용자 요청 2026-12-09: "여러 개 필터 기능 넣을 수 있게"). 새 조건은
/// 여기에 한 칸 더하고 [matches]에 한 줄 더하면 된다. 서로 함께 고를 수 없는
/// 조건(문장에서 ↔ 직접 추가)은 [conflicts]에 적는다 - 화면이 하나를 고르면
/// 다른 쪽을 끈다.
enum WordTestFilter {
  /// 복습 기한이 오늘이거나 지난 단어(복습을 한 번도 안 한 새 단어 포함).
  due('오늘 복습할 단어'),

  /// 복습이나 게임에서 틀렸고 아직 다시 익히지 못한 단어([WordReview.isMissed]).
  missed(wordMissedLabel),

  /// 등급이 Lv.3 이하인 단어(복습에서 연달아 맞힌 횟수가 2 이하).
  learning('아직 익히는 중'),

  /// 최근 [recentDays]일 안에 넣은 단어.
  recent('최근 7일에 넣은 단어'),

  /// 문장에서 건진 단어.
  fromSentence('문장에서 건진 단어'),

  /// 직접 넣은 단어.
  manual('직접 넣은 단어');

  const WordTestFilter(this.label);

  final String label;

  static const int recentDays = 7;

  /// '아직 익히는 중'의 끝. 연달아 맞힌 횟수가 이 값 이하면 익히는 중이다.
  static const int learningMaxStreak = 2;

  /// 함께 고르면 남는 단어가 없는 짝.
  Set<WordTestFilter> get conflicts => switch (this) {
        fromSentence => {manual},
        manual => {fromSentence},
        _ => const {},
      };

  bool matches(MyWord word, WordReview? review, DateTime now) => switch (this) {
        due => WordReview.isDue(review, now),
        missed => review?.isMissed ?? false,
        learning => (review?.step ?? 0) <= learningMaxStreak,
        recent => word.addedAt != null &&
            !word.addedAt!.isBefore(
                DateTime(now.year, now.month, now.day - recentDays + 1)),
        fromSentence => word.sourceSentenceId.isNotEmpty,
        manual => word.sourceSentenceId.isEmpty,
      };
}

/// 조건 하나를 켜거나 끈다. 켤 때 함께 고를 수 없는 조건은 끈다.
Set<WordTestFilter> toggleWordTestFilter(
    Set<WordTestFilter> selected, WordTestFilter filter) {
  if (selected.contains(filter)) return {...selected}..remove(filter);
  return {...selected.difference(filter.conflicts), filter};
}

/// 문제를 내는 방향.
enum WordTestDirection {
  /// 단어를 보고 뜻을 쓴다.
  wordToMeaning('단어 보고 뜻 쓰기'),

  /// 뜻을 보고 단어를 쓴다.
  meaningToWord('뜻 보고 단어 쓰기'),

  /// 반씩 섞는다.
  mixed('섞어서');

  const WordTestDirection(this.label);
  final String label;
}

/// 시험지 설정.
class WordTestOptions {
  const WordTestOptions({
    required this.language,
    this.filters = const {},
    this.topic = '',
    this.direction = WordTestDirection.wordToMeaning,
    this.count = 20,
    this.includeAnswerKey = true,
  });

  /// 언어 이름('영어'·'일본어'·'중국어'). 시험지 한 장에는 한 언어만 둔다.
  final String language;
  final Set<WordTestFilter> filters;

  /// 이 주제의 단어만. 비어 있으면 모든 주제.
  final String topic;
  final WordTestDirection direction;

  /// 문제 수. null이면 남은 단어 모두.
  final int? count;
  final bool includeAnswerKey;

  static const countChoices = <int?>[10, 20, 30, 50, null];
}

/// 지난번에 고른 문제 유형·문제 수·정답지를 기기에 적어 둔다. 시험지를 되풀이해
/// 만드는 사람은 늘 같은 것을 고른다(12-29).
///
/// 어떤 단어로 낼지는 적지 않는다. 저번에 건 조건이 남아 있으면 단어가 왜 적은지
/// 모른다.
class WordTestOptionsStore {
  const WordTestOptionsStore._();

  static const String key = 'word_test_options';

  /// [base]에 지난번에 고른 것을 얹는다. 없거나 못 읽으면 [base] 그대로다.
  static Future<WordTestOptions> load(WordTestOptions base) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
      final count = saved.containsKey('count') ? saved['count'] : base.count;
      return WordTestOptions(
        language: base.language,
        filters: base.filters,
        topic: base.topic,
        direction: WordTestDirection.values.asNameMap()[saved['direction']] ??
            base.direction,
        count: WordTestOptions.countChoices.contains(count)
            ? count as int?
            : base.count,
        includeAnswerKey: saved['answerKey'] as bool? ?? base.includeAnswerKey,
      );
    } catch (_) {
      return base;
    }
  }

  static Future<void> save(WordTestOptions options) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          key,
          jsonEncode({
            'direction': options.direction.name,
            'count': options.count,
            'answerKey': options.includeAnswerKey,
          }));
    } catch (_) {
      // 못 적어도 이번 시험지는 고른 대로 만든다.
    }
  }
}

/// 거른 결과. 몇 개가 남았고 뜻이 없어 몇 개를 뺐는지 화면이 알린다.
class WordTestPool {
  const WordTestPool({required this.words, required this.withoutMeaning});

  /// 시험에 쓸 수 있는 단어(뜻이 있는 것).
  final List<MyWord> words;

  /// 조건에는 맞지만 뜻이 비어 뺀 단어 수. 뜻이 없으면 채점할 수 없다.
  final int withoutMeaning;
}

/// 언어와 조건으로 단어를 거른다. 순서는 [words] 그대로(오래된 순).
WordTestPool wordTestPool(
  List<MyWord> words,
  Map<String, WordReview> reviews,
  WordTestOptions options,
  DateTime now,
) {
  final matched = [
    for (final w in words)
      if (w.language == options.language &&
          w.word.trim().isNotEmpty &&
          (options.topic.isEmpty || w.topic == options.topic) &&
          options.filters.every((f) => f.matches(w, reviews[w.id], now)))
        w,
  ];
  final usable = matched.where((w) => w.meaning.trim().isNotEmpty).toList();
  return WordTestPool(
      words: usable, withoutMeaning: matched.length - usable.length);
}

/// 문제 하나.
class WordTestQuestion {
  const WordTestQuestion({
    required this.number,
    required this.prompt,
    required this.answer,
    required this.asksMeaning,
  });

  /// 1부터.
  final int number;

  /// 시험지에 적는 말.
  final String prompt;

  /// 정답지에 적는 말.
  final String answer;

  /// 뜻을 쓰는 문제인지(아니면 단어를 쓰는 문제).
  final bool asksMeaning;

  /// 정답지 한 줄에 적는 단어와 뜻(방향과 상관없이 단어가 앞).
  String get word => asksMeaning ? prompt : answer;
  String get meaning => asksMeaning ? answer : prompt;
}

/// 정답지에 적는 뜻의 글자 수. 맞게 적은 뜻이 정답지에 없으면 채점할 수 없어
/// 문제의 뜻(40자)보다 길게 둔다(손님 눈 목록 27 '오2', 12-26).
const int wordTestAnswerMeaningMax = 60;

/// 문제로 적을 뜻. 여러 줄은 한 줄로 잇고, 너무 길면 자른다 - 칸 하나에
/// 세 줄까지만 들어간다.
String wordTestMeaningText(String meaning, {int max = 40}) {
  final oneLine = meaning
      .split(RegExp(r'\s*\n\s*'))
      .where((part) => part.trim().isNotEmpty)
      .join(' / ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final runes = oneLine.runes.toList();
  if (runes.length <= max) return oneLine;
  return '${String.fromCharCodes(runes.take(max - 1)).trimRight()}…';
}

/// 거른 단어에서 문제를 만든다. [random]은 테스트가 고정한다.
List<WordTestQuestion> buildWordTestQuestions(
  WordTestPool pool,
  WordTestOptions options, {
  Random? random,
}) {
  final rng = random ?? Random();
  // 늘 무작위로 고른다. '최근에 넣은 순'·'많이 틀린 순'은 '어떤 단어로'의 조건과
  // 같은 일이라 뺐다(사용자 요청 12-28).
  final picked = ([...pool.words]..shuffle(rng))
      .take(options.count ?? pool.words.length)
      .toList(growable: false);

  // 섞기는 반반으로 나눈 뒤 섞는다. 하나씩 동전을 던지면 한쪽으로 쏠린다.
  final asksMeaning = switch (options.direction) {
    WordTestDirection.wordToMeaning => List.filled(picked.length, true),
    WordTestDirection.meaningToWord => List.filled(picked.length, false),
    WordTestDirection.mixed => [
        for (var i = 0; i < picked.length; i++) i < (picked.length + 1) ~/ 2
      ]..shuffle(rng),
  };

  return [
    for (final (i, w) in picked.indexed)
      WordTestQuestion(
        number: i + 1,
        prompt: asksMeaning[i] ? w.word.trim() : wordTestMeaningText(w.meaning),
        answer: asksMeaning[i]
            ? wordTestMeaningText(w.meaning, max: wordTestAnswerMeaningMax)
            : w.word.trim(),
        asksMeaning: asksMeaning[i],
      ),
  ];
}

/// 시험지 한 장에 들어가는 문제 수: 두 단 × 단마다 줄 수.
const wordTestRowsPerColumn = 20;
const wordTestQuestionsPerPage = wordTestRowsPerColumn * 2;

/// 정답지 한 장에 들어가는 줄 수: 두 단 × 단마다 줄 수.
const wordTestAnswerRowsPerColumn = 25;
const wordTestAnswersPerPage = wordTestAnswerRowsPerColumn * 2;

/// [perPage]개씩 나눈다. 비어 있으면 빈 목록.
List<List<T>> paginateWordTest<T>(List<T> items, int perPage) => [
      for (var start = 0; start < items.length; start += perPage)
        items.sublist(start, min(start + perPage, items.length)),
    ];

/// 한 페이지를 두 단으로 나눈다. 왼쪽 단을 먼저 위에서 아래로 채운다
/// (1~20번이 왼쪽, 21~40번이 오른쪽).
(List<T>, List<T>) splitWordTestColumns<T>(List<T> page, int rowsPerColumn) =>
    page.length <= rowsPerColumn
        ? (page, <T>[])
        : (page.sublist(0, rowsPerColumn), page.sublist(rowsPerColumn));

/// 앱 글꼴(IBM Plex Sans KR)에 없는 글자를 그리려고 더 받는 글꼴.
enum WordTestExtraFont {
  /// 일본어 가나·한자.
  japanese,

  /// 중국어 간체.
  chinese,

  /// 악센트가 붙은 라틴 문자 등 그 밖의 글자.
  latin,
}

/// 한·중·일 글자(가나, 한자, 전각 기호)인지.
bool isCjkRune(int rune) =>
    (rune >= 0x3000 && rune <= 0x30FF) || // CJK 기호, 히라가나, 가타카나
    (rune >= 0x31F0 && rune <= 0x31FF) || // 가타카나 확장
    (rune >= 0x3400 && rune <= 0x4DBF) || // 한자 확장 A
    (rune >= 0x4E00 && rune <= 0x9FFF) || // 한자
    (rune >= 0xF900 && rune <= 0xFAFF) || // 호환 한자
    (rune >= 0xFF00 && rune <= 0xFFEF); // 전각·반각

/// [texts]를 그리는 데 앱 글꼴 말고 더 받아야 할 글꼴. 앱 글꼴에 있는 글자는
/// [hasGlyph]가 참을 낸다. 한자는 중국어 단어장이면 간체로, 아니면 일본어로
/// 그린다.
Set<WordTestExtraFont> wordTestExtraFonts(
  Iterable<String> texts, {
  required bool Function(int rune) hasGlyph,
  required String language,
}) {
  final needed = <WordTestExtraFont>{};
  for (final text in texts) {
    for (final rune in text.runes) {
      if (rune <= 0x20 || hasGlyph(rune)) continue;
      if (isCjkRune(rune)) {
        needed.add(language == '중국어'
            ? WordTestExtraFont.chinese
            : WordTestExtraFont.japanese);
      } else {
        needed.add(WordTestExtraFont.latin);
      }
    }
  }
  return needed;
}

/// 시험지 위에 적는 제목.
String wordTestTitle(String language) => '$language 단어 시험';

/// 시험지 위 한 줄: 방향과 문제 수.
String wordTestSubtitle(List<WordTestQuestion> questions) {
  final meaning = questions.where((q) => q.asksMeaning).length;
  final word = questions.length - meaning;
  final how = meaning == 0
      ? '뜻을 보고 단어를 쓰세요'
      : word == 0
          ? '단어를 보고 뜻을 쓰세요'
          : '단어는 뜻을, 뜻은 단어를 쓰세요';
  return '$how · ${questions.length}문제';
}

/// 시험지 날짜('2026. 12. 9.').
String wordTestDateText(DateTime now) =>
    '${now.year}. ${now.month}. ${now.day}.';

/// 내보낼 파일 이름. 백업·문장단어 파일과 같은 꼴.
String wordTestFileName(String language, DateTime now) =>
    'Parrokit_단어시험_${language}_${fileTimeStamp(now)}.pdf';
