// 단어에서 그 단어가 나온 문장·클립을 찾아가는 사람(12-27, 손님 눈 목록 41 '거3').
//
// 단어 상세에는 예문만 있고 그 문장이나 클립으로 가는 길이 없었다. 보관함 검색은
// 글자가 든 것만 찾아, go를 치면 good·ago가 나오고 went는 안 나왔다.
//
// 실행: flutter test test/features/collection/word_places_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_base_form.dart';
import 'package:parrokit/core/content/word_places.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_places_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

DefaultConversationSentence _sentence(String text, {String language = '영어'}) =>
    DefaultConversationSentence(
        id: 'my-$text',
        language: language,
        text: text,
        translation: '뜻',
        pronunciation: '',
        topic: '');

ClipSegmentRef _line(String text, {int clip = 7, int line = 0}) =>
    ClipSegmentRef(
        clipId: clip,
        clipTitle: '여행 영상',
        segmentId: line,
        startMs: line * 1000,
        endMs: line * 1000 + 900,
        original: text,
        line: line);

MyWord _word(String word, {String language = '영어', String meaning = ''}) =>
    MyWord(id: 'w', language: language, word: word, meaning: meaning);

class _Lines implements ClipSegmentSource {
  _Lines(this.lines);
  final List<ClipSegmentRef> lines;
  @override
  Future<List<ClipSegmentRef>> loadSegments() async => lines;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// [texts] 가운데 [word]가 나온다고 본 것.
  Future<List<String>> found(String word, List<String> texts,
      {String language = '영어', String meaning = ''}) async {
    final places = await findWordPlaces(
        _word(word, language: language, meaning: meaning),
        sentences: [
          for (final text in texts) _sentence(text, language: language)
        ],
        lines: const []);
    return [for (final s in places.sentences) s.text];
  }

  group('영어', () {
    test('꼴이 바뀐 것도 찾고, 글자만 든 것은 안 찾는다', () async {
      expect(
          await found('go', [
            'She went home.',
            'A good dog, long ago.',
            'I am going.',
            'Let’s go!',
            'It has gone.',
          ]),
          ['She went home.', 'I am going.', 'Let’s go!', 'It has gone.']);
      expect(await found('give up', ['He gave up.', 'Give it to me.']),
          ['He gave up.']);
    });

    test('바뀐 꼴로 담은 단어는 그대로 나온 것이 먼저다', () async {
      expect(await found('coffees', ['One coffee, please.', 'Two coffees.']),
          ['Two coffees.', 'One coffee, please.']);
      expect(await found('went', ['I go home.', 'I went home.']),
          ['I went home.', 'I go home.']);
      expect(
          await found('running', ['I run every day.']), ['I run every day.']);
    });

    test('끝이 닮은 다른 낱말은 안 찾는다', () async {
      expect(await found('see', ['A seed grows.', 'I see.']), ['I see.']);
      expect(await found('the', ['One thing.']), isEmpty);
      expect(await found('new', ['Any news?']), isEmpty);
      expect(await found('even', ['This evening.']), isEmpty);
      expect(await found('us', ['I used it.']), isEmpty);
      expect(await found('car', ['She is caring.']), isEmpty);
      expect(await found('use', ['I used it.']), ['I used it.']);
      expect(await found('thing', ['The end.']), isEmpty);
    });

    test('꾸미는 말은 비교급도 찾는다', () async {
      expect(await found('happy', ['The happiest day.'], meaning: '행복한'),
          ['The happiest day.']);
    });
  });

  group('일본어·중국어', () {
    test('바뀐 꼴을 찾는다', () async {
      expect(await found('食べる', ['昨日食べました。', '水をください。'], language: '일본어'),
          ['昨日食べました。']);
      expect(await found('行きます', ['学校に行った。', '銀行はどこですか。'], language: '일본어'),
          ['学校に行った。']);
      expect(await found('食べます', ['もう食べた。'], language: '일본어'), ['もう食べた。']);
      expect(await found('咖啡', ['请给我一杯咖啡。', '你好。'], language: '중국어'),
          ['请给我一杯咖啡。']);
    });

    test('ます로 담은 말의 원형', () {
      List<String> of(String word) => baseFormsOf(word, language: '일본어');
      expect(of('行きます'), contains('行く'));
      expect(of('起きます'), contains('起きる'));
      expect(of('食べます'), ['食べる']);
      expect(of('話しました'), contains('話す'));
      expect(of('勉強します'), contains('勉強する'));
      expect(of('します'), ['する']);
      expect(of('水'), isEmpty);
    });
  });

  test('다른 언어의 문장과 자막 줄은 빼고 찾는다', () async {
    final places =
        await findWordPlaces(_word('先生', language: '일본어'), sentences: [
      _sentence('先生です。', language: '일본어'),
      _sentence('老师和先生', language: '중국어'),
    ], lines: [
      _line('先生、おはようございます。'),
      _line('这位先生是谁？', line: 1),
    ]);
    expect([for (final s in places.sentences) s.text], ['先生です。']);
    expect([for (final l in places.lines) l.original], ['先生、おはようございます。']);
  });

  test('바뀐 꼴이 아닌 낱말에서는 끝을 떼지 않는다', () {
    for (final word in ['thing', 'seed', 'news', 'evening', 'hundred']) {
      expect(guessBaseForms(word), isEmpty, reason: word);
    }
    expect(guessBaseForms('hoping'), ['hope']);
    expect(guessBaseForms('hopping'), contains('hop'));
    expect(guessBaseForms('opened'), contains('open'));
    expect(guessBaseForms('playing'), contains('play'));
    expect(guessBaseForms('seeing'), contains('see'));
  });

  group('단어 상세의 구역', () {
    Future<GoRouter> open(
      WidgetTester tester, {
      required List<DefaultConversationSentence> sentences,
      required List<ClipSegmentRef> lines,
    }) async {
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                // 검색 창 위에 단어 상세가 떠 있는 것처럼 창을 둘 겹친다.
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (context) => TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SingleChildScrollView(
                        child: WordPlacesSection(
                          word: _word('coffee'),
                          accountId: 'guest',
                          loadSentences: () async => sentences,
                          lineSource: _Lines(lines),
                        ),
                      ),
                    ),
                    child: const Text('단어'),
                  ),
                ),
                child: const Text('검색'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/clips/play',
          builder: (_, state) => Scaffold(body: Text('재생 ${state.uri}')),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('검색'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('단어'));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('자막 줄을 누르면 창을 모두 닫고 그 줄에서 연다', (tester) async {
      final router = await open(tester,
          sentences: [_sentence('Coffee, please.')],
          lines: [_line('Nope.'), _line('I love coffee.', line: 1)]);
      expect(find.text('나온 문장·클립 2'), findsOneWidget);
      await tester.tap(find.text('I love coffee.'));
      await tester.pumpAndSettle();
      expect(find.text('재생 ${AppRoutes.clipsPlayPathOf(7, segment: 1)}'),
          findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('검색'), findsOneWidget);
      expect(find.text('단어', skipOffstage: false), findsNothing);
    });

    testWidgets('셋만 보이고 더 보기로 나머지를 편다', (tester) async {
      await open(tester, sentences: [
        for (var i = 0; i < 5; i++) _sentence('Coffee $i'),
      ], lines: [
        _line('More coffee'),
      ]);
      expect(find.text('나온 문장·클립 6'), findsOneWidget);
      expect(find.text('Coffee 2'), findsOneWidget);
      expect(find.text('Coffee 3'), findsNothing);
      await tester.tap(find.text('더 보기 3'));
      await tester.pumpAndSettle();
      expect(find.text('Coffee 4'), findsOneWidget);
      expect(find.text('More coffee'), findsOneWidget);
      expect(find.byKey(const ValueKey('word-places-more')), findsNothing);
    });

    // 클립은 창을 닫고 연다. 전에는 클립을 보고 뒤로 누르면 단어 상세가 사라져
    // 있어, 다음 줄을 보려면 단어를 다시 열고 줄을 다시 찾아야 했다(12-28).
    // 돌아왔다고 알려 주면 부르는 쪽이 창을 다시 띄운다.
    group('클립을 보고 돌아오면', () {
      Future<GoRouter> openWith(WidgetTester tester,
          {required void Function(int shown, ClipSegmentRef line)
              onBack}) async {
        final router = GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => SingleChildScrollView(
                      child: WordPlacesSection(
                        word: _word('coffee'),
                        accountId: 'guest',
                        loadSentences: () async => [
                          for (var i = 0; i < 5; i++) _sentence('Coffee $i'),
                        ],
                        lineSource: _Lines([_line('More coffee', line: 4)]),
                        onBackFromClip: onBack,
                      ),
                    ),
                  ),
                  child: const Text('단어'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/clips/play',
            builder: (_, state) => Scaffold(body: Text('재생 ${state.uri}')),
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.tap(find.text('단어'));
        await tester.pumpAndSettle();
        return router;
      }

      testWidgets('펴 둔 줄 수와 함께 알린다', (tester) async {
        final backs = <(int, int?)>[];
        final router = await openWith(tester,
            onBack: (shown, line) => backs.add((shown, line.line)));
        await tester.tap(find.text('더 보기 3'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('More coffee'));
        await tester.pumpAndSettle();
        expect(find.textContaining('재생 '), findsOneWidget);
        expect(backs, isEmpty, reason: '클립을 보는 동안은 부르지 않는다');

        router.pop();
        await tester.pumpAndSettle();
        expect(backs, [
          (WordPlacesSection.firstCount + WordPlacesSection.moreCount, 4),
        ]);
      });

      testWidgets('다시 띄울 때는 그만큼 펴서 보인다', (tester) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WordPlacesSection(
                word: _word('coffee'),
                accountId: 'guest',
                loadSentences: () async => [
                  for (var i = 0; i < 5; i++) _sentence('Coffee $i'),
                ],
                lineSource: _Lines([_line('More coffee')]),
                initialShown: 23,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Coffee 4'), findsOneWidget);
        expect(find.text('More coffee'), findsOneWidget);
        expect(find.byKey(const ValueKey('word-places-more')), findsNothing);
      });
    });

    testWidgets('나온 곳이 없으면 아무것도 안 보인다', (tester) async {
      await open(tester, sentences: [_sentence('Tea')], lines: const []);
      expect(find.byKey(const ValueKey('word-places-title')), findsNothing);
    });
  });
}
