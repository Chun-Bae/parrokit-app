// 보관함 검색의 종류별 한도와 '더 있음'(정리 잡 반복 567).
//
// `searchLibrary`는 종류마다 [limit]보다 하나 더 찾아 보고, 넘으면 잘라서
// '더 있음'을 켠다. 기존 테스트(`library_search_test`)는 문장과 제목으로 찾은
// 클립만 넘치게 해 봤다. 단어 쪽 `take(limit + 1)`을 `take(limit)`으로 줄여도
// 다 통과했다 - 그러면 단어가 딱 한도만큼 넘쳐도 '더 있음'이 영영 안 켜진다.
//
// 실행: flutter test test/features/collection/library_search_limits_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';

MyWord _word(int i) =>
    MyWord(id: 'w$i', language: '영어', word: 'apple$i', meaning: '사과');

ClipSegmentRef _line(int clipId) => ClipSegmentRef(
    clipId: clipId,
    clipTitle: '클립$clipId',
    segmentId: clipId,
    startMs: 0,
    endMs: 1000,
    original: 'an apple a day');

void main() {
  group('단어', () {
    test('한도를 넘으면 한도만큼 자르고 더 있다고 한다', () {
      final data =
          LibrarySearchData(words: [for (var i = 0; i < 3; i++) _word(i)]);
      final result = searchLibrary('apple', data, limit: 2);
      // 최근에 넣은 것(목록의 뒤쪽)이 먼저다. 전에는 저장된 차례라 옛것 둘이
      // 남고 방금 넣은 단어가 잘렸다(군더더기 덜기, 12-28).
      expect(result.words.map((w) => w.id), ['w2', 'w1']);
      expect(result.moreWords, isTrue);
    });

    test('딱 한도만큼이면 더 있다고 하지 않는다', () {
      final data =
          LibrarySearchData(words: [for (var i = 0; i < 2; i++) _word(i)]);
      final result = searchLibrary('apple', data, limit: 2);
      expect(result.words, hasLength(2));
      expect(result.moreWords, isFalse);
    });
  });

  group('자막으로 찾은 클립', () {
    test('한도를 넘으면 한도만큼 자르고 더 있다고 한다', () {
      final data =
          LibrarySearchData(segments: [for (var i = 1; i <= 3; i++) _line(i)]);
      final result = searchLibrary('apple', data, limit: 2);
      expect(result.clips.map((c) => c.clipId), [1, 2]);
      expect(result.moreClips, isTrue);
    });

    test('딱 한도만큼이면 더 있다고 하지 않는다', () {
      final data =
          LibrarySearchData(segments: [for (var i = 1; i <= 2; i++) _line(i)]);
      final result = searchLibrary('apple', data, limit: 2);
      expect(result.clips, hasLength(2));
      expect(result.moreClips, isFalse);
    });
  });

  // 단어의 예문은 원문이나 해석 중 하나만 맞아도 찾는다. 기존 테스트는 예문
  // 원문으로만 찾아서 `has(e.text) || has(e.translation)`을 `&&`로 바꿔도
  // 통과했다(정리 잡 반복 654).
  test('단어는 예문 해석만 맞아도 찾는다', () {
    final data = LibrarySearchData(words: [
      MyWord(id: 'w1', language: '영어', word: 'meet', examples: const [
        WordExample(text: 'Nice to meet you', translation: '만나서 반가워요'),
      ]),
    ]);
    expect(searchLibrary('반가워', data).words.map((w) => w.id), ['w1']);
  });

  // '전체' 칩의 '더 있음'은 셋 중 하나만 넘쳐도 켠다. 문장이 넘치는 때만 봐서
  // `moreSentences || moreWords || moreClips`의 뒤 `||`를 `&&`로 바꿔도 통과했다.
  test('전체의 더 있음은 단어나 클립 하나만 넘쳐도 켠다', () {
    for (final results in const [
      LibrarySearchResults(moreSentences: true),
      LibrarySearchResults(moreWords: true),
      LibrarySearchResults(moreClips: true),
    ]) {
      expect(kindHasMore(results, LibrarySearchKind.all), isTrue);
    }
    expect(kindHasMore(const LibrarySearchResults(), LibrarySearchKind.all),
        isFalse);
  });
}
