import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';

ClipSegmentRef seg(String original, {int clip = 1, int start = 0}) =>
    ClipSegmentRef(
      clipId: clip,
      clipTitle: '클립$clip',
      segmentId: clip * 1000 + start,
      startMs: start,
      endMs: start + 2000,
      original: original,
    );

class FakeSource implements ClipSegmentSource {
  FakeSource(this.segments);
  final List<ClipSegmentRef> segments;

  @override
  Future<List<ClipSegmentRef>> loadSegments() async => segments;
}

void main() {
  test('같은 문장, 포함, 비슷한 문장 순으로 찾는다', () {
    final matches = matchClipSegments('How was your day?', [
      seg('Well, how was your day? Tell me.', clip: 2),
      seg('How was your day', clip: 1),
      seg('How was your dya?', clip: 3),
      seg('Nice weather today', clip: 4),
    ]);
    expect(matches.map((m) => m.segment.clipId), [1, 2, 3]);
    expect(matches.map((m) => m.kind),
        [ClipMatchKind.exact, ClipMatchKind.contains, ClipMatchKind.similar]);
  });

  // 같은 종류 안에서는 점수가 높은 것이 먼저다. '포함'은 점수가 곧 짧은
  // 자막이라 길이 차례와 겹친다. 그래서 점수 차례를 뒤집어도 전체 테스트가
  // 다 통과했다(정리 잡 반복 561). '비슷한 문장'에서 **더 길지만 더 비슷한**
  // 자막을 두어 점수 차례만 가른다.
  test('비슷한 문장끼리는 더 비슷한 것이 먼저다(길이보다 점수)', () {
    final matches = matchClipSegments('I would like a cup of coffee', [
      seg('I would love a cup of coffee', clip: 1), // 0.909, 22자
      seg('I would liked a cup of coffees', clip: 2), // 0.917, 24자
      seg('I would like a cup of coffe', clip: 3), // 0.955, 21자
    ]);
    expect(matches.map((m) => m.kind).toSet(), {ClipMatchKind.similar});
    expect(matches.map((m) => m.segment.clipId), [3, 2, 1]);
  });

  // 종류도 점수도 같으면(같은 문장끼리는 늘 1) 원문이 짧은 자막이 먼저다.
  test('종류·점수가 같으면 원문이 짧은 자막이 먼저다', () {
    final matches = matchClipSegments('How was your day', [
      seg('How... was... your day?!', clip: 1),
      seg('how was your day', clip: 2),
    ]);
    expect(matches.map((m) => m.kind).toSet(), {ClipMatchKind.exact});
    expect(matches.map((m) => m.segment.clipId), [2, 1]);
  });

  // 두 문턱에 딱 맞을 때(정리 잡 반복 590). `>=`를 `>`로 바꿔도 다 통과했다.
  // - '포함'은 내 문장이 딱 [clipContainsMinLength](4)글자여도 본다
  // - '비슷한 문장'은 점수가 딱 [clipSimilarMinScore](0.8)여도 본다
  //   (점수 = 순서 지킨 공통 글자 수 / 긴 쪽 길이 → hello·hellx는 4/5)
  test('문턱에 딱 맞으면 포함·비슷한 문장으로 본다', () {
    final contains = matchClipSegments('Wait', [seg('Wait for me', clip: 1)]);
    expect(contains.single.kind, ClipMatchKind.contains);

    final similar = matchClipSegments('hello', [seg('hellx', clip: 2)]);
    expect(similar.single.kind, ClipMatchKind.similar);
    expect(similar.single.score, clipSimilarMinScore);
  });

  test('공백, 문장부호, 대소문자는 무시한다', () {
    final matches =
        matchClipSegments('Hello there!', [seg('  HELLO,   there ')]);
    expect(matches.single.kind, ClipMatchKind.exact);
  });

  test('짧은 문장은 포함으로 판정하지 않는다', () {
    expect(matchClipSegments('Hi', [seg('Oh, hi there everyone')]), isEmpty);
    expect(
        matchClipSegments('Hi', [seg('hi!')]).single.kind, ClipMatchKind.exact);
  });

  test('일본어도 글자 단위로 찾는다', () {
    final matches = matchClipSegments('こんにちは', [seg('はい、こんにちは。元気ですか')]);
    expect(matches.single.kind, ClipMatchKind.contains);
  });

  test('일본어·중국어는 세 글자 문장도 포함으로 찾는다', () {
    for (final (mine, line) in [
      ('你好吗？', '嗨，你好吗？我很好。'),
      ('大丈夫？', 'ねえ、大丈夫？顔色が悪いよ。'),
    ]) {
      expect(matchClipSegments(mine, [seg(line)]).single.kind,
          ClipMatchKind.contains,
          reason: mine);
    }
    expect(matchClipSegments('我很', [seg('我很好。')]), isEmpty);
    expect(matchClipSegments('Yes', [seg('Yes, I am fine')]), isEmpty);
  });

  test('같은 클립의 같은 구간 중복은 한 번만, 개수는 제한한다', () {
    final dup = matchClipSegments('Hello there', [
      seg('Hello there', start: 500),
      seg('Hello there', start: 500),
    ]);
    expect(dup, hasLength(1));
    final many = matchClipSegments(
        'Hello there',
        [
          for (var i = 0; i < 20; i++) seg('Hello there', clip: i),
        ],
        limit: 5);
    expect(many, hasLength(5));
  });

  test('빈 문장은 아무것도 찾지 않는다', () {
    expect(matchClipSegments('  !! ', [seg('Hello')]), isEmpty);
  });

  test('finder는 소스의 자막으로 찾고, 연결 전에는 준비 중 예외를 던진다', () async {
    final finder = ClipSentenceFinder(FakeSource([seg('Good morning')]));
    expect(
        (await finder.find('good morning')).single.kind, ClipMatchKind.exact);
    expect(
      const ClipSentenceFinder(UnavailableClipSegmentSource()).find('x'),
      throwsA(isA<ClipSearchUnavailable>()),
    );
  });
}
