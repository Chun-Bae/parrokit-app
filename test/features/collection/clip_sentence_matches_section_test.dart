import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/clip_sentence_matches_section.dart';

class _Source implements ClipSegmentSource {
  _Source(this.segments);
  final List<ClipSegmentRef> segments;

  @override
  Future<List<ClipSegmentRef>> loadSegments() async => segments;
}

Widget app(ClipSentenceMatchesSection section) =>
    MaterialApp(home: Scaffold(body: section));

void main() {
  testWidgets('누르기 전에는 제목과 단추만 있다', (tester) async {
    final finder = ClipSentenceFinder(_Source(const []));
    await tester.pumpWidget(
        app(ClipSentenceMatchesSection(sentence: 'Hello', finder: finder)));

    // 5차에 '눌러 보면 … 찾아 줘요.'를 붙였다가, 제목과 단추가 이미 그 말이라
    // 뺐다(군더더기 덜기, 12-28).
    expect(find.byKey(const ValueKey('clip-search-idle-hint')), findsNothing);
    expect(find.textContaining('눌러 보면'), findsNothing);
    expect(find.byKey(const ValueKey('search-clips')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-clips')));
    await tester.pump();
    await tester.pump();

    // 한 번 찾고 나면 안내 대신 결과가 자리를 잡는다.
    expect(find.byKey(const ValueKey('clip-search-idle-hint')), findsNothing);
    expect(find.textContaining('들어간 클립이 없어요'), findsOneWidget);
  });

  testWidgets('연결 전에는 준비 중 안내를 보여준다', (tester) async {
    await tester
        .pumpWidget(app(const ClipSentenceMatchesSection(sentence: 'Hello')));
    await tester.tap(find.byKey(const ValueKey('search-clips')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('아직 준비 중이에요'), findsOneWidget);
  });

  testWidgets('찾은 클립은 자막, 제목, 종류와 함께 보여준다', (tester) async {
    final finder = ClipSentenceFinder(_Source([
      const ClipSegmentRef(
          clipId: 1,
          clipTitle: '여행 브이로그',
          segmentId: 1,
          startMs: 65000,
          endMs: 67000,
          original: 'Hello there!'),
    ]));
    await tester.pumpWidget(app(
        ClipSentenceMatchesSection(sentence: 'hello there', finder: finder)));
    await tester.tap(find.byKey(const ValueKey('search-clips')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('여행 브이로그 · 1:05 · 같은 문장'), findsOneWidget);
  });

  testWidgets('맞는 클립이 없으면 없다고 알려준다', (tester) async {
    final finder = ClipSentenceFinder(_Source(const []));
    await tester.pumpWidget(
        app(ClipSentenceMatchesSection(sentence: 'Hello', finder: finder)));
    await tester.tap(find.byKey(const ValueKey('search-clips')));
    await tester.pump();
    await tester.pump();
    expect(find.text('이 문장이 들어간 클립이 없어요.'), findsOneWidget);
  });

  // 자막 시각을 플레이어 시계와 같은 함수로 적는다(정리 잡 반복 326). 전에는
  // 같은 'm:ss'를 이 화면이 손으로 다시 지었다.
  group('자막 시각(반복 326)', () {
    Future<void> showMatch(WidgetTester tester, int startMs) async {
      final finder = ClipSentenceFinder(_Source([
        ClipSegmentRef(
            clipId: 1,
            clipTitle: '제목',
            segmentId: 1,
            startMs: startMs,
            endMs: startMs + 1000,
            original: 'Hello there!'),
      ]));
      await tester.pumpWidget(app(
          ClipSentenceMatchesSection(sentence: 'hello there', finder: finder)));
      await tester.tap(find.byKey(const ValueKey('search-clips')));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('1분이 안 되면 0:03, 5분 끝이면 5:00', (tester) async {
      await showMatch(tester, 3900);
      expect(find.text('제목 · 0:03 · 같은 문장'), findsOneWidget);
      await showMatch(tester, 300000);
      expect(find.text('제목 · 5:00 · 같은 문장'), findsOneWidget);
    });

    test('클립 길이(5분) 안에서는 예전 손 계산과 글자까지 같다', () {
      String old(int ms) {
        final seconds = ms ~/ 1000;
        return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
      }

      for (var ms = 0; ms <= 5 * 60 * 1000; ms += 250) {
        expect(clipClock(ms), old(ms), reason: '$ms ms');
      }
    });

    test('이 화면이 시각을 손으로 짓지 않는다', () {
      final code = File(
              'lib/features/collection/shell/presentation/widgets/clip_sentence_matches_section.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, contains('clipClock(match.segment.startMs)'));
      expect(code, isNot(contains('padLeft')));
    });
  });
}
