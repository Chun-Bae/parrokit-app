// 보관함 검색(5차): 예전엔 입력칸만 있고 아무것도 찾지 않았다.
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sentence = DefaultConversationSentence(
  id: 's1',
  language: '영어',
  text: 'Nice to meet you',
  translation: '만나서 반가워요',
  pronunciation: '나이스 투 밋 유',
  topic: '인사',
);
const _other = DefaultConversationSentence(
  id: 's2',
  language: '일본어',
  text: 'おはようございます',
  translation: '안녕하세요',
  pronunciation: '오하요 고자이마스',
  topic: '인사',
);
final _word = MyWord(
    id: 'w1',
    language: '영어',
    word: 'meet',
    meaning: '만나다',
    example: 'Nice to meet you');

ClipSegmentRef _segment(int clipId, String title, String original,
        [String translation = '']) =>
    ClipSegmentRef(
      clipId: clipId,
      clipTitle: title,
      segmentId: clipId * 10,
      startMs: 0,
      endMs: 1000,
      original: original,
      translation: translation,
      line: 3,
    );

final _data = LibrarySearchData(
  sentences: const [_sentence, _other],
  words: [_word],
  clips: const [(1, '여행 영어'), (2, '드라마 장면')],
  segments: [
    _segment(1, '여행 영어', 'Where is the station?', '역이 어디예요?'),
    _segment(2, '드라마 장면', 'Nice to meet you, too', '저도 반가워요'),
    _segment(2, '드라마 장면', 'See you', '또 봐요'),
  ],
);

void main() {
  test('찾는 단어가 예문에만 그 말이 든 단어보다 먼저 나온다(거3, 12-27)', () {
    MyWord word(String text, {String meaning = '뜻', String example = ''}) =>
        MyWord(
            id: text,
            language: '영어',
            word: text,
            meaning: meaning,
            example: example);
    final found = searchLibrary(
        'go',
        LibrarySearchData(words: [
          word('ticket', example: 'I have to go.'),
          word('leave', meaning: '떠나다(go away)'),
          word('good'),
          word('go'),
        ]));
    expect([for (final w in found.words) w.word],
        ['go', 'good', 'leave', 'ticket']);
  });

  // 저장된 차례(옛것부터)로 보여 줘서, 방금 넣은 문장이 맨 끝에 나오고 맞는 것이
  // 한도를 넘으면 아예 안 보였다(에뮬레이터에서 봄, 12-28). 보관함 탭과 같이
  // 최근에 넣은 것이 먼저다.
  group('찾은 것의 차례', () {
    DefaultConversationSentence sentence(String id, String text,
            {String translation = '뜻'}) =>
        DefaultConversationSentence(
            id: id,
            language: '영어',
            text: text,
            translation: translation,
            pronunciation: '',
            topic: '내 문장');

    test('문장은 최근에 넣은 것이 먼저다', () {
      final found = searchLibrary(
          'coffee',
          LibrarySearchData(sentences: [
            sentence('old', 'Coffee first.'),
            sentence('mid', 'More coffee, please.'),
            sentence('new', 'Coffee to go.'),
          ]));
      expect([for (final s in found.sentences) s.id], ['new', 'mid', 'old']);
    });

    test('문장이 맞은 것이 뜻만 맞은 것보다 먼저다', () {
      final found = searchLibrary(
          'qa',
          LibrarySearchData(sentences: [
            sentence('text-old', 'QA sample one'),
            sentence('meaning-mid', 'Good job', translation: 'qa meaning'),
            sentence('text-new', 'QA sample two'),
            sentence('meaning-new', 'See you', translation: 'qa later'),
          ]));
      expect([for (final s in found.sentences) s.id],
          ['text-new', 'text-old', 'meaning-new', 'meaning-mid']);
    });

    test('한도를 넘으면 옛것이 잘리고 방금 넣은 것은 남는다', () {
      final found = searchLibrary(
          'line',
          LibrarySearchData(sentences: [
            for (var i = 0; i < 30; i++) sentence('s$i', 'Line $i'),
          ]),
          limit: 5);
      expect(found.moreSentences, isTrue);
      expect(found.sentences.take(5).map((s) => s.id),
          ['s29', 's28', 's27', 's26', 's25']);
    });

    test('단어도 길이가 같으면 최근에 넣은 것이 먼저다', () {
      MyWord word(String id, String text, {String meaning = '뜻'}) =>
          MyWord(id: id, language: '영어', word: text, meaning: meaning);
      final found = searchLibrary(
          'ca',
          LibrarySearchData(words: [
            word('old', 'cat'),
            word('long', 'cable'),
            word('new', 'cap'),
            word('meaning-old', 'dog', meaning: 'ca one'),
            word('meaning-new', 'pig', meaning: 'ca two'),
          ]));
      expect([for (final w in found.words) w.id],
          ['new', 'old', 'long', 'meaning-new', 'meaning-old']);
    });
  });

  group('searchLibrary', () {
    test('빈 검색어는 아무것도 찾지 않는다', () {
      expect(searchLibrary('  ', _data).isEmpty, isTrue);
    });

    test('문장·단어·클립 자막을 함께 찾고 대소문자는 무시한다', () {
      final r = searchLibrary('MEET', _data);
      expect(r.sentences.map((s) => s.id), ['s1']);
      expect(r.words.map((w) => w.id), ['w1']);
      expect(r.clips.single.clipId, 2);
      expect(r.clips.single.line, 'Nice to meet you, too');
    });

    test('뜻·해석으로도 찾고, 띄어쓰기는 무시한다', () {
      expect(searchLibrary('안녕 하세요', _data).sentences.map((s) => s.id), ['s2']);
      expect(searchLibrary('만나다', _data).words, hasLength(1));
      expect(searchLibrary('역이', _data).clips.single.clipId, 1);
    });

    test('클립은 제목이 맞으면 줄 없이 한 번만, 자막이 여러 줄 맞아도 한 번만', () {
      final byTitle = searchLibrary('여행', _data).clips;
      expect(byTitle.single.line, isNull);

      final byLines = searchLibrary('you', _data).clips;
      expect(byLines.map((c) => c.clipId), [2]);
    });

    // 폴더 이름으로 찾으면 그 안의 클립이 하나도 안 나왔다('헤2', 12-26).
    test('클립은 폴더와 태그로도 찾고 무엇이 맞았는지 적는다', () {
      const data = LibrarySearchData(
        clips: [(1, '첫째 날'), (2, '둘째 날'), (3, '오사카 밤')],
        folders: {1: '여행/오사카', 2: '드라마', 3: '여행/오사카'},
        tags: {
          2: ['공항', '오사카'],
        },
      );
      expect(searchLibrary('오사카', data).clips.map((c) => (c.clipId, c.line)), [
        (3, null),
        (1, '폴더 · 여행 › 오사카'),
        (2, '태그 · 오사카'),
      ]);
      expect(searchLibrary('여행', data).clips, hasLength(2));
      expect(searchLibrary('#공항', data).clips.single.line, '태그 · 공항');
      expect(searchLibrary('행오', data).clips, isEmpty,
          reason: '폴더 이름 둘에 걸친 글자는 아니다');
    });

    test('종류마다 limit개까지만', () {
      final many =
          LibrarySearchData(clips: [for (var i = 0; i < 30; i++) (i, '클립 $i')]);
      final cut = searchLibrary('클립', many, limit: 5);
      expect(cut.clips, hasLength(5));
      expect(cut.moreClips, isTrue);
      expect(searchLibrary('클립 5', many, limit: 5).moreClips, isFalse);
    });
  });

  group('LibrarySearchSheet', () {
    Future<List<(int, int?)>> open(WidgetTester tester) async {
      final opened = <(int, int?)>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SizedBox(
                  height: 500,
                  child: LibrarySearchSheet(
                    accountId: 'guest',
                    onOpenClip: (id, {segment}) => opened.add((id, segment)),
                    load: () async => _data,
                  ),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('못 불러오면 다시 시도할 수 있고, 되면 결과가 나온다(5차 395)', (tester) async {
      var attempts = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 500,
            child: LibrarySearchSheet(
              accountId: 'guest',
              onOpenClip: (_, {segment}) {},
              load: () async {
                attempts++;
                // 첫 번만 실패한다. '다시 시도'가 정말 다시 읽는지 본다.
                if (attempts == 1) throw Exception('network');
                return _data;
              },
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('불러오지 못했어요.'), findsOneWidget);
      final retry = find.byKey(const ValueKey('library-search-retry'));
      expect(retry, findsOneWidget);

      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('불러오지 못했어요.'), findsNothing);

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'meet');
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('library-search-results')), findsOneWidget);
    });

    testWidgets('치면 종류별로 결과가 나오고, 없으면 안내한다', (tester) async {
      await open(tester);
      // 찾는 범위는 못 찾았을 때만 적는다(12-29).
      expect(find.textContaining('에서 찾아요'), findsNothing);

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'meet');
      await tester.pump();
      expect(find.text('문장 1'), findsOneWidget);
      expect(find.text('단어 1'), findsOneWidget);
      expect(find.text('클립 1'), findsOneWidget);
      expect(find.text('드라마 장면'), findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'zzz');
      await tester.pump();
      expect(
          find.byKey(const ValueKey('library-search-empty')), findsOneWidget);
      // 하나도 못 찾으면 고를 것이 없는 거르기 칩은 숨긴다(5차).
      expect(find.byKey(const ValueKey('library-search-kinds')), findsNothing);
      // 한 줄만 적어 두면 무엇을 더 해 볼지 알 수 없었다(5차 485).
      final hint = find.byKey(const ValueKey('library-search-empty-hint'));
      expect(hint, findsOneWidget);
      expect(tester.widget<Text>(hint).data, librarySearchNoResultHint);
      expect(librarySearchNoResultHint, contains('다른 말로'));
      // 찾는 범위는 빈 칸일 때와 같은 말을 쓴다.
      expect(librarySearchNoResultHint, contains(librarySearchScopeHint));
      // 고른 종류를 탓하지 않는다. 칩이 숨은 채 '단어가 없어요'만 뜨면
      // 그 말이 나온 까닭을 볼 수 없다(5차 485).
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('library-search-empty')))
              .data,
          "'zzz' 검색 결과가 없어요.");
    });

    // 제목으로 찾은 클립은 자막 줄이 없다(정리 잡 반복 857). 위 테스트는 자막으로
    // 찾은 클립만 그려서, 빈 줄의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면
    // 제목으로 찾은 클립마다 'x'라는 둘째 줄이 붙는다.
    testWidgets('제목으로 찾은 클립은 둘째 줄이 없고, 자막으로 찾은 클립은 그 줄을 보인다', (tester) async {
      await open(tester);
      ListTile tileOf(String title) => tester.widget<ListTile>(
          find.ancestor(of: find.text(title), matching: find.byType(ListTile)));

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), '여행 영어');
      await tester.pump();
      expect(tileOf('여행 영어').subtitle, isNull);

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'see you');
      await tester.pump();
      expect((tileOf('드라마 장면').subtitle! as Text).data, 'See you');
    });

    testWidgets('어디에도 없으면 고른 종류를 탓하지 않는다(5차 485)', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'e');
      await tester.pump();
      // 종류를 '단어'로 좁혀 둔다.
      await tester.tap(find.byKey(const ValueKey('library-search-kind-words')));
      await tester.pump();
      // 어디에도 없는 말을 찾으면 칩이 숨는다.
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'zzqq');
      await tester.pump();

      expect(find.byKey(const ValueKey('library-search-kinds')), findsNothing);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('library-search-empty')))
              .data,
          "'zzqq' 검색 결과가 없어요.");
    });

    testWidgets('한 종류만 걸러 빈 결과일 때 조사를 맞춰 말한다', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'e');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('library-search-kind-clips')));
      await tester.pump();
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), '여행 영어');
      await tester.pump();

      final empty = find.byKey(const ValueKey('library-search-empty'));
      if (empty.evaluate().isNotEmpty) {
        // '클립이(가) 없어요'처럼 두 가지를 함께 쓰지 않는다.
        expect(tester.widget<Text>(empty).data!.contains('('), isFalse);
      }
    });

    testWidgets('클립을 누르면 검색 창을 닫고 그 클립을 연다', (tester) async {
      final opened = await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), '역이');
      await tester.pump();
      await tester.tap(find.text('여행 영어'));
      await tester.pumpAndSettle();

      expect(opened, [(1, 3)], reason: '자막으로 찾았으면 그 줄에서 연다');
      expect(find.byType(LibrarySearchSheet), findsNothing);
    });

    // 결과를 열었다 닫으면 검색 칸이 다시 잡혀 자판이 올라오고, 보던 결과를
    // 가렸다(에뮬레이터, 12-28). 열 때 칸에서 손을 뗀다.
    testWidgets('문장을 열었다 닫아도 검색 칸이 다시 잡히지 않는다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 500,
            child: LibrarySearchSheet(
              accountId: 'guest',
              onOpenClip: (_, {segment}) {},
              load: () async => _data,
              showSentence: (context, sentence) => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  content: Text('상세 ${sentence.text}'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('상세 닫기')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      bool typing() => tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode
          .hasFocus;

      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'meet');
      await tester.pump();
      expect(typing(), isTrue, reason: '치는 동안은 칸이 잡혀 있다');

      await tester.tap(find.text(_sentence.text));
      await tester.pumpAndSettle();
      expect(find.text('상세 닫기'), findsOneWidget);

      await tester.tap(find.text('상세 닫기'));
      await tester.pumpAndSettle();
      expect(find.text(_sentence.text), findsOneWidget, reason: '결과는 그대로');
      expect(typing(), isFalse, reason: '돌아와도 자판을 올리지 않는다');
    });

    // 클립은 검색 창을 닫고 연다. 전에는 클립 하나를 보고 뒤로 누르면 검색이
    // 사라져 다시 열고 낱말을 다시 적어야 했다(에뮬레이터, 12-28). 부르는 쪽이
    // 적은 낱말과 고른 종류를 들고 있다가 같은 내용으로 다시 띄운다.
    group('다시 띄울 때 이어 가기', () {
      Future<void> openWith(
          WidgetTester tester, LibrarySearchMemory memory) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 500,
              child: LibrarySearchSheet(
                accountId: 'guest',
                onOpenClip: (_, {segment}) {},
                load: () async => _data,
                memory: memory,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }

      TextField field(WidgetTester tester) => tester.widget<TextField>(
          find.byKey(const ValueKey('library-search-field')));

      testWidgets('적은 낱말과 고른 종류를 적어 둔다', (tester) async {
        final memory = LibrarySearchMemory();
        await openWith(tester, memory);
        expect(field(tester).autofocus, isTrue, reason: '처음 열 때는 바로 적게 한다');

        // 두 종류에서 찾아야 칩이 뜬다(12-28).
        await tester.enterText(
            find.byKey(const ValueKey('library-search-field')), 'e');
        await tester.pump();
        expect(memory.query, 'e');
        expect(memory.kind, LibrarySearchKind.all);

        await tester
            .tap(find.byKey(const ValueKey('library-search-kind-clips')));
        await tester.pump();
        expect(memory.kind, LibrarySearchKind.clips);
      });

      testWidgets('적어 둔 낱말과 종류로 시작하고, 자판은 올리지 않는다', (tester) async {
        final memory = LibrarySearchMemory()
          ..query = 'e'
          ..kind = LibrarySearchKind.clips;
        await openWith(tester, memory);

        expect(field(tester).controller!.text, 'e');
        expect(field(tester).autofocus, isFalse);
        expect(find.text('여행 영어'), findsOneWidget);
        expect(
            tester
                .widget<ChoiceChip>(
                    find.byKey(const ValueKey('library-search-kind-clips')))
                .selected,
            isTrue);
      });
    });

    testWidgets('종류를 고르면 그 종류만 보여 준다', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'e');
      await tester.pump();
      // 처음에는 전체라 문장과 클립이 함께 보인다.
      expect(
          find.byKey(const ValueKey('library-search-kinds')), findsOneWidget);
      expect(find.text('여행 영어'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('library-search-kind-words')));
      await tester.pump();
      expect(find.text('여행 영어'), findsNothing);
    });
  });

  group('종류 고르기', () {
    test('고른 종류만 남는다', () {
      final all = searchLibrary('e', _data);
      expect(filterByKind(all, LibrarySearchKind.all), same(all));

      final onlyWords = filterByKind(all, LibrarySearchKind.words);
      expect(onlyWords.words, all.words);
      expect(onlyWords.sentences, isEmpty);
      expect(onlyWords.clips, isEmpty);

      final onlyClips = filterByKind(all, LibrarySearchKind.clips);
      expect(onlyClips.clips, all.clips);
      expect(onlyClips.sentences, isEmpty);

      // 문장만(정리 잡 반복 482). 잘렸다는 표시(more)도 함께 넘긴다.
      final many = searchLibrary('요', _data, limit: 1); // 문장 둘 다 뜻에 '요'
      final onlySentences = filterByKind(many, LibrarySearchKind.sentences);
      expect(onlySentences.sentences, many.sentences);
      expect(onlySentences.moreSentences, many.moreSentences);
      expect(onlySentences.moreSentences, isTrue);
      expect(onlySentences.words, isEmpty);
      expect(onlySentences.clips, isEmpty);
    });

    test('칩에 보이는 수는 종류별 결과 수이고 전체는 그 합이다', () {
      final all = searchLibrary('e', _data);
      expect(kindCount(all, LibrarySearchKind.sentences), all.sentences.length);
      expect(kindCount(all, LibrarySearchKind.words), all.words.length);
      expect(kindCount(all, LibrarySearchKind.clips), all.clips.length);
      expect(kindCount(all, LibrarySearchKind.all),
          all.sentences.length + all.words.length + all.clips.length);
    });

    test('더 있어서 잘랐으면 칩도 구역 머리와 같이 +를 붙인다(5차 393)', () {
      // 같은 글자가 든 문장을 한도보다 많이 만든다.
      final many = [
        for (var i = 0; i < 25; i++)
          DefaultConversationSentence(
            id: 'm$i',
            language: '영어',
            text: 'apple number $i',
            translation: '사과 $i',
            pronunciation: '애플 $i',
            topic: '인사',
          ),
      ];
      final results =
          searchLibrary('apple', LibrarySearchData(sentences: many));

      expect(results.sentences.length, 20);
      expect(results.moreSentences, isTrue);
      expect(kindHasMore(results, LibrarySearchKind.sentences), isTrue);
      expect(kindHasMore(results, LibrarySearchKind.all), isTrue);
      // 전에는 칩이 '문장 20개'라고만 해서 딱 20개뿐인 것처럼 보였다.
      expect(kindCountText(results, LibrarySearchKind.sentences), '20+');
      expect(kindCountText(results, LibrarySearchKind.all), '20+');
    });

    test('다 보여 줬으면 +를 붙이지 않는다', () {
      final results = searchLibrary('meet', _data);
      expect(kindHasMore(results, LibrarySearchKind.all), isFalse);
      expect(kindCountText(results, LibrarySearchKind.sentences),
          '${results.sentences.length}');
    });

    test('불러오지 못하면 다시 시도할 길을 준다', () {
      final source = File('lib/features/collection/shell/presentation/'
              'library_search.dart')
          .readAsStringSync();
      expect(source.contains("ValueKey('library-search-retry')"), isTrue);
      final code = source
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code.contains('창을 닫고 다시 열어 주세요'), isFalse,
          reason: '다시 읽을 수 있는데 닫으라고만 하지 않는다');
    });

    test('목소리 시트도 닫으라고만 하지 않는다(5차 393)', () {
      final source = File('lib/features/content-studio/tts/presentation/'
              'widgets/tts_elevenlabs_voice_selection_sheet.dart')
          .readAsStringSync();
      expect(source.contains("ValueKey('retry-elevenlabs-voices')"), isTrue);
      final code = source
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code.contains('창을 닫고 다시 열어 주세요'), isFalse);
      // 억양을 고를 때마다 목록을 다시 읽지 않도록 일을 들고 있는다.
      expect(code.contains('late Future<List<TtsElevenLabsVoice>> _voices'),
          isTrue);
    });
  });

  // 불러올 함수를 안 주면 기기 저장(문장·단어)과 보관함 DB(클립·자막)에서 읽는다
  // (정리 잡 반복 482). 앱은 늘 이 길이다 - 테스트는 지금까지 load를 줬다.
  group('기본으로 불러오기', () {
    Future<void> openDefault(WidgetTester tester,
        {AppDatabase? db, ClipProvider? clips}) async {
      Widget app = MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 600,
            child: LibrarySearchSheet(
                accountId: 'me', onOpenClip: (_, {segment}) {}),
          ),
        ),
      );
      if (clips != null) {
        app = ChangeNotifierProvider<ClipProvider?>.value(
            value: clips, child: app);
      }
      if (db != null) app = Provider<AppDatabase?>.value(value: db, child: app);
      await tester.pumpWidget(app);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
    }

    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
    }

    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('그 계정의 문장·단어를 찾고 다른 계정 것은 안 찾는다(보관함 없이)', (tester) async {
      await tester.runAsync(() async {
        await MySentenceStore.add('me', language: '영어', text: 'Mine sentence');
        await MySentenceStore.add('guest',
            language: '영어', text: 'Guest sentence');
        await MyWordStore.add('me',
            language: '영어', word: 'mineword', meaning: '내 단어 뜻');
      });
      await openDefault(tester);
      await search(tester, 'sentence');
      expect(find.text('Mine sentence'), findsOneWidget);
      expect(find.text('Guest sentence'), findsNothing);
      // 입력칸에도 같은 글이 있으니 결과 줄에만 있는 뜻으로 본다.
      await search(tester, 'mineword');
      expect(find.textContaining('내 단어 뜻'), findsOneWidget);
    });

    testWidgets('보관함이 있으면 보이는 클립의 자막도 찾는다', (tester) async {
      final db = AppDatabase.withExecutor(NativeDatabase.memory());
      final clips = ClipProvider(db, currentUid: () => null);
      addTearDown(() async {
        clips.dispose();
        await db.close();
      });
      await tester.runAsync(() async {
        final folder = await db.collectionsDao.findOrCreate('여행/오사카', 'local');
        final id = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '공항 장면',
            filePath: '/x.mp4',
            durationMs: 5000,
            collectionId: Value(folder.id)));
        await attachTagToClip(db, id, '비행기');
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: id,
            startMs: 0,
            endMs: 1000,
            original: 'Boarding pass please',
            pron: '',
            trans: '탑승권 주세요'));
      });
      await openDefault(tester, db: db, clips: clips);
      await search(tester, 'boarding');
      expect(find.textContaining('Boarding pass please'), findsOneWidget);
      await search(tester, '장면');
      expect(find.text('공항 장면'), findsWidgets);
      await search(tester, '오사카');
      expect(find.text('폴더 · 여행 › 오사카'), findsOneWidget);
      await search(tester, '비행기');
      expect(find.text('태그 · 비행기'), findsOneWidget);
    });
  });
}
