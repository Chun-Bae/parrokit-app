// 문장 상세의 '이 문장이 나오는 클립' - 실패·기다림·결과 누르기(정리 잡 반복 511).
//
// 안내·준비 중·결과 글·없음은 `clip_sentence_matches_section_test`가 본다.
// 남은 것: 찾다 터지면 다시 하라고 하고 다시 찾을 수 있다. 찾는 동안은
// 단추를 막는다(두 번 눌러 두 번 찾지 않게). 결과를 누르면 **상세 창을
// 먼저 닫고** 그 클립 플레이어를 연다 - 연 채로 열면 플레이어가 창 아래에
// 깔린다.
//
// 실행: flutter test test/features/collection/clip_sentence_matches_tap_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/clip_sentence_matches_section.dart';

const _hello = ClipSegmentRef(
    clipId: 7,
    clipTitle: '여행 브이로그',
    segmentId: 1,
    startMs: 3000,
    endMs: 4000,
    original: 'Hello there!',
    line: 2);

/// [answers]를 차례로 쓴다. 예외면 던지고, Completer면 그것을 기다린다.
class _Source implements ClipSegmentSource {
  _Source(this.answers);
  final List<Object> answers;
  int loads = 0;

  @override
  Future<List<ClipSegmentRef>> loadSegments() async {
    final answer = answers[loads++];
    if (answer is Exception) throw answer;
    if (answer is Completer<List<ClipSegmentRef>>) return answer.future;
    return answer as List<ClipSegmentRef>;
  }
}

void main() {
  Future<void> pump(WidgetTester tester, _Source source) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ClipSentenceMatchesSection(
            sentence: 'hello there', finder: ClipSentenceFinder(source)),
      ),
    ));
  }

  Future<void> search(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('search-clips')));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('찾다 터지면 다시 하라고 하고, 다시 찾으면 결과가 나온다', (tester) async {
    final source = _Source([
      Exception('db'),
      [_hello],
    ]);
    await pump(tester, source);
    await search(tester);
    expect(find.text('클립을 찾지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('다시 찾기'), findsOneWidget);

    await search(tester);
    expect(source.loads, 2);
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-search-message')), findsNothing);
  });

  testWidgets('찾는 동안은 단추를 막고 도는 표시를 보인다', (tester) async {
    final pending = Completer<List<ClipSegmentRef>>();
    final source = _Source([pending]);
    await pump(tester, source);
    await search(tester);
    final button =
        tester.widget<TextButton>(find.byKey(const ValueKey('search-clips')));
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('search-clips')));
    expect(source.loads, 1, reason: '두 번 찾지 않는다');

    pending.complete(const []);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('이 문장이 들어간 클립이 없어요.'), findsOneWidget);
  });

  testWidgets('결과를 누르면 상세 창을 닫고 그 클립 플레이어를 연다', (tester) async {
    String? opened;
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => ClipSentenceMatchesSection(
                    sentence: 'hello there',
                    finder: ClipSentenceFinder(_Source([
                      [_hello]
                    ]))),
              ),
              child: const Text('상세'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/clips/play',
        builder: (_, state) {
          opened = state.uri.toString();
          return const Scaffold(body: Text('플레이어'));
        },
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('상세'));
    await tester.pumpAndSettle();
    await search(tester);

    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    expect(find.text('플레이어'), findsOneWidget);
    expect(opened, AppRoutes.clipsPlayPathOf(7, segment: 2));
    // 플레이어 밑에 상세 창이 남아 있지 않다. 덮인 것은 화면 밖이라 그냥
    // 찾으면 안 보이므로 뒤로 돌아가 본다.
    expect(find.byType(ClipSentenceMatchesSection, skipOffstage: false),
        findsNothing,
        reason: '상세 창은 닫힌다');
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('상세'), findsOneWidget);
    expect(find.byType(ClipSentenceMatchesSection), findsNothing);
  });

  // 클립은 상세 창을 닫고 연다. 전에는 클립을 보고 뒤로 누르면 보던 창이 사라져
  // 있어, 찾은 클립이 여럿이면 문장을 다시 열고 다시 찾아야 했다(에뮬레이터,
  // 12-28). 돌아왔다고 알려 주면 부르는 쪽이 창을 다시 띄운다.
  testWidgets('찾은 클립을 보고 돌아오면 부르는 쪽에 알린다', (tester) async {
    var backs = 0;
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => ClipSentenceMatchesSection(
                    sentence: 'hello there',
                    onBackFromClip: () => backs++,
                    finder: ClipSentenceFinder(_Source([
                      [_hello]
                    ]))),
              ),
              child: const Text('상세'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/clips/play',
        builder: (_, __) => const Scaffold(body: Text('플레이어')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('상세'));
    await tester.pumpAndSettle();
    await search(tester);

    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    expect(find.text('플레이어'), findsOneWidget);
    expect(backs, 0, reason: '클립을 보는 동안은 부르지 않는다');

    router.pop();
    await tester.pumpAndSettle();
    expect(backs, 1);
  });

  // 검색 위에서 연 상세가 클립을 보러 가면 창이 다 닫힌다. 전에는 돌아왔을 때
  // 상세만 다시 뜨고 밑의 검색은 사라져 있었다(12-28).
  testWidgets('검색 위에서 열었으면 돌아올 때 검색부터 다시 띄운다', (tester) async {
    final order = <String>[];
    reopenSearchAfterClip = () => order.add('검색');
    addTearDown(() => reopenSearchAfterClip = null);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => ClipSentenceMatchesSection(
                    sentence: 'hello there',
                    onBackFromClip: () => order.add('상세'),
                    finder: ClipSentenceFinder(_Source([
                      [_hello]
                    ]))),
              ),
              child: const Text('상세'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/clips/play',
        builder: (_, __) => const Scaffold(body: Text('플레이어')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('상세'));
    await tester.pumpAndSettle();
    await search(tester);
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    // 검색 창이 닫히며 비워져도, 누를 때 집어 둔 것을 쓴다.
    reopenSearchAfterClip = null;
    expect(order, isEmpty);

    router.pop();
    await tester.pumpAndSettle();
    expect(order, ['검색', '상세']);
  });

  testWidgets('다시 띄울 때는 누르지 않아도 찾아 보인다', (tester) async {
    final source = _Source([
      [_hello]
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ClipSentenceMatchesSection(
              sentence: 'hello there',
              searchAtOnce: true,
              finder: ClipSentenceFinder(source)),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(source.loads, 1);
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('다시 찾기'), findsOneWidget);
  });
}
