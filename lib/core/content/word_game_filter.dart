// 단어 게임에 낼 단어를 거르는 조건(2026-12-11, 사용자 요청).
//
// 고르기 시트의 톱니바퀴에서 정하고, 모든 게임에 똑같이 적용한다. 복습할
// 때가 된 단어만 낼지, 어느 등급의 단어를 낼지, 한 판에 몇 문제를 낼지다.
//
// 어느 단어가 복습할 때인지는 여기서 판단하지 않고 받는다(기한 판단은
// `word_review_entry.dart` 한 곳에만 둔다).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_grade.dart';
import 'package:parrokit/core/content/word_review_store.dart';

/// 이만큼 단어가 있어야 게임을 할 수 있다(2026-12-11, 사용자 요청).
const int wordGameMinWords = 10;

/// 한 판의 문제 수로 고를 수 있는 것(2026-12-11). 기본은
/// [wordGameQuestionCount]다.
const List<int> wordGameCountOptions = [5, 10, 20];

/// 게임에 낼 단어를 거르는 조건과 한 판의 문제 수.
@immutable
class WordGameFilter {
  const WordGameFilter({
    this.dueOnly = false,
    this.missedOnly = false,
    this.levels = const {},
    this.count = wordGameQuestionCount,
    this.topic = '',
  });

  /// 저장된 글에서 읽는다. 못 읽으면 조건 없음.
  factory WordGameFilter.decode(String? raw) {
    // 빈 글은 아래에서 읽지 못해 조건 없음이 된다.
    if (raw == null) return none;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return none;
      final levels = json['levels'];
      final count = json['count'];
      return WordGameFilter(
        dueOnly: json['due'] == true,
        // 고를 수 있는 수가 아니면(예전에 적은 것, 손상된 것) 기본으로 둔다.
        count: wordGameCountOptions.contains(count)
            ? count as int
            : wordGameQuestionCount,
        levels: {
          if (levels is List)
            for (final level in levels)
              if (level is int) level,
        },
      );
    } catch (_) {
      return none;
    }
  }

  /// 조건 없음: 모든 단어를 낸다.
  static const WordGameFilter none = WordGameFilter();

  /// 복습할 때가 된 단어만 낸다.
  final bool dueOnly;

  /// 틀린 단어만 낸다([WordReview.isMissed]). [topic]처럼 단어 탭에서 보던 것으로
  /// 열리므로 기기에 적어 두지 않는다.
  final bool missedOnly;

  /// 낼 등급(Lv.1부터). 비어 있으면 모든 등급.
  final Set<int> levels;

  /// 한 판에 내는 문제 수. 짝 맞추기는 판 크기가 정해져 있어 따르지 않는다.
  final int count;

  /// 이 주제의 단어만 낸다. 비어 있으면 모든 주제. 단어 탭에서 보던 주제로 열리므로
  /// 기기에 적어 두지 않는다.
  final String topic;

  /// 거르는 것이 있는지. 문제 수는 거르는 것이 아니다.
  bool get isActive =>
      dueOnly || missedOnly || levels.isNotEmpty || topic.isNotEmpty;

  WordGameFilter copyWith(
          {bool? dueOnly,
          bool? missedOnly,
          Set<int>? levels,
          int? count,
          String? topic}) =>
      WordGameFilter(
        dueOnly: dueOnly ?? this.dueOnly,
        missedOnly: missedOnly ?? this.missedOnly,
        levels: levels ?? this.levels,
        count: count ?? this.count,
        topic: topic ?? this.topic,
      );

  /// [level]을 고른 등급에 넣거나 뺀다.
  WordGameFilter toggleLevel(int level) => copyWith(
        levels: levels.contains(level)
            ? ({...levels}..remove(level))
            : {...levels, level},
      );

  /// [words] 가운데 조건에 맞는 단어. [dueIds]는 복습할 때가 된 단어의 id다.
  List<MyWord> apply(
    List<MyWord> words, {
    required Map<String, WordReview> reviews,
    required Set<String> dueIds,
  }) {
    if (!isActive) return words;
    return [
      for (final word in words)
        if ((topic.isEmpty || word.topic == topic) &&
            (!dueOnly || dueIds.contains(word.id)) &&
            (!missedOnly || (reviews[word.id]?.isMissed ?? false)) &&
            (levels.isEmpty ||
                levels.contains(wordGradeOf(reviews[word.id]).level)))
          word,
    ];
  }

  String encode() => jsonEncode({
        'due': dueOnly,
        'levels': levels.toList()..sort(),
        'count': count,
      });

  @override
  bool operator ==(Object other) =>
      other is WordGameFilter &&
      other.dueOnly == dueOnly &&
      other.missedOnly == missedOnly &&
      other.count == count &&
      other.topic == topic &&
      setEquals(other.levels, levels);

  @override
  int get hashCode => Object.hash(
      dueOnly, missedOnly, count, topic, Object.hashAllUnordered(levels));
}

/// [words]에 있는 등급을 낮은 것부터. 톱니바퀴가 이 등급만 칩으로 보인다.
List<int> wordGameLevelsIn(
  List<MyWord> words,
  Map<String, WordReview> reviews,
) =>
    {for (final word in words) wordGradeOf(reviews[word.id]).level}.toList()
      ..sort();

/// 게임 조건을 기기에 적어 둔다. 계정·언어와 상관없이 하나다.
class WordGameFilterStore {
  const WordGameFilterStore._();

  static const String key = 'word_game_filter';

  /// 적어 둔 조건. 없거나 못 읽으면 조건 없음.
  static Future<WordGameFilter> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return WordGameFilter.decode(prefs.getString(key));
    } catch (_) {
      return WordGameFilter.none;
    }
  }

  static Future<void> save(WordGameFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, filter.encode());
    } catch (_) {
      // 못 적어도 이번 판은 고른 조건대로 한다.
    }
  }
}
