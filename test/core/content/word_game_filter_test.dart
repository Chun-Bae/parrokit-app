// 단어 게임에 낼 단어를 거르는 조건(2026-12-11, 사용자 요청).
//
// 복습할 단어만 낼지, 어느 등급을 낼지 고른다. 둘 다 고르면 둘 다 맞는
// 단어만 낸다. 고른 것은 기기에 적어 두고, 못 읽으면 조건 없음으로 돌아간다.
//
// 실행: flutter test test/core/content/word_game_filter_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id) =>
    MyWord(id: id, language: '영어', word: 'word-$id', meaning: '뜻-$id');

void main() {
  final words = [
    for (final id in ['a', 'b', 'c', 'd']) _word(id)
  ];
  // a: Lv.1(기록 없음), b: Lv.2, c: Lv.2, d: Lv.4
  const reviews = {
    'b': WordReview(step: 1),
    'c': WordReview(step: 1),
    'd': WordReview(step: 3),
  };
  const dueIds = {'a', 'b'};

  List<String> idsOf(WordGameFilter filter) => [
        for (final word
            in filter.apply(words, reviews: reviews, dueIds: dueIds))
          word.id,
      ];

  group('거르기', () {
    test('조건이 없으면 모든 단어를 그대로 낸다', () {
      expect(WordGameFilter.none.isActive, isFalse);
      expect(idsOf(WordGameFilter.none), ['a', 'b', 'c', 'd']);
    });

    test('복습할 단어만: 복습할 때가 된 단어만 낸다', () {
      const filter = WordGameFilter(dueOnly: true);
      expect(filter.isActive, isTrue);
      expect(idsOf(filter), ['a', 'b']);
    });

    test('등급: 고른 등급의 단어만 낸다. 기록이 없으면 Lv.1이다', () {
      expect(idsOf(const WordGameFilter(levels: {2})), ['b', 'c']);
      expect(idsOf(const WordGameFilter(levels: {1, 4})), ['a', 'd']);
      expect(idsOf(const WordGameFilter(levels: {7})), isEmpty);
    });

    test('둘 다 고르면 둘 다 맞는 단어만 낸다', () {
      expect(idsOf(const WordGameFilter(dueOnly: true, levels: {2})), ['b']);
    });

    test('단어에 있는 등급을 낮은 것부터 꺼낸다', () {
      expect(wordGameLevelsIn(words, reviews), [1, 2, 4]);
      // 단어가 어떤 차례로 와도 낮은 등급부터다.
      expect(wordGameLevelsIn(words.reversed.toList(), reviews), [1, 2, 4]);
      expect(wordGameLevelsIn(const [], reviews), isEmpty);
    });

    test('등급은 누를 때마다 들어가고 빠진다', () {
      final on = WordGameFilter.none.toggleLevel(3);
      expect(on.levels, {3});
      expect(on.toggleLevel(2).levels, {2, 3});
      expect(on.toggleLevel(3), WordGameFilter.none);
    });
  });

  group('적어 두기', () {
    test('적은 것을 그대로 읽는다', () {
      const filter = WordGameFilter(dueOnly: true, levels: {3, 1});
      expect(WordGameFilter.decode(filter.encode()), filter);
      expect(filter.encode(), '{"due":true,"levels":[1,3],"count":10}');
    });

    test('문제 수: 고를 수 있는 것만 읽고, 아니면 기본 10문제다', () {
      expect(wordGameCountOptions, [5, 10, 20]);
      expect(WordGameFilter.none.count, 10);
      const five = WordGameFilter(count: 5);
      expect(WordGameFilter.decode(five.encode()), five);
      expect(five, isNot(WordGameFilter.none));
      expect(five.isActive, isFalse, reason: '문제 수는 거르는 것이 아니다');
      for (final raw in ['{"count":7}', '{"count":"20"}', '{"due":false}']) {
        expect(WordGameFilter.decode(raw).count, 10, reason: raw);
      }
      expect(WordGameFilter.decode('{"count":20,"due":true}'),
          const WordGameFilter(dueOnly: true, count: 20));
    });

    test('조건 하나를 바꿔도 나머지는 그대로다', () {
      const filter = WordGameFilter(dueOnly: true, levels: {2, 3});
      expect(filter.copyWith(count: 5),
          const WordGameFilter(dueOnly: true, levels: {2, 3}, count: 5));
      expect(filter.copyWith(dueOnly: false).levels, {2, 3});
      expect(filter.copyWith(levels: {1}).dueOnly, isTrue);
    });

    test('문제 수는 다른 조건을 바꿔도 그대로다', () {
      const filter = WordGameFilter(count: 20);
      expect(filter.toggleLevel(2).count, 20);
      expect(filter.copyWith(dueOnly: true).count, 20);
      expect(filter.copyWith(count: 5).count, 5);
    });

    test('없거나 못 읽는 글은 조건 없음이다', () {
      for (final raw in [null, '', 'not json', '[]', '{"levels":"x"}']) {
        expect(WordGameFilter.decode(raw), WordGameFilter.none, reason: '$raw');
      }
      expect(WordGameFilter.decode('{"due":"yes","levels":[2,"x",3]}'),
          const WordGameFilter(levels: {2, 3}),
          reason: '읽을 수 있는 칸만 읽는다');
    });

    test('기기에 적고 다시 읽는다', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await WordGameFilterStore.load(), WordGameFilter.none);

      const filter = WordGameFilter(dueOnly: true, levels: {2});
      await WordGameFilterStore.save(filter);
      expect(await WordGameFilterStore.load(), filter);

      SharedPreferences.setMockInitialValues(
          {WordGameFilterStore.key: '{broken'});
      expect(await WordGameFilterStore.load(), WordGameFilter.none);
    });
  });

  test('게임은 단어 10개부터다', () {
    expect(wordGameMinWords, 10);
  });

  // 저장 이름이 바뀌면 이미 쓰는 사람의 조건이 말없이 사라진다. 저장해 둔 이름
  // 그대로 읽는지 묶는다(2026-12-13 - 이름을 바꿔 망가뜨려도 저장하고 읽는
  // 테스트는 같은 이름을 쓰니 통과했다).
  test('이미 저장해 둔 이름으로 읽는다', () async {
    SharedPreferences.setMockInitialValues({
      'word_game_filter': '{"due":true,"levels":[2],"count":20}',
    });
    expect(await WordGameFilterStore.load(),
        const WordGameFilter(dueOnly: true, levels: {2}, count: 20));
    // 빈 글은 조건 없음이다.
    SharedPreferences.setMockInitialValues({'word_game_filter': ''});
    expect(await WordGameFilterStore.load(), WordGameFilter.none);
  });
}
