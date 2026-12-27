// 클립의 자막 줄을 책갈피로 내 문장에 담는다(손님 눈 목록 48 '르3', 12-27).
//
// 전에는 줄에서 단어만 담을 수 있어, 마음에 드는 줄은 외워 두었다가 문장 추가
// 창에 손으로 적어야 했다.
//
// 실행: flutter test test/features/collection/clip_player/line_sentences_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/presentation/line_sentences.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/segment_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

Segment _line(int id, String text, {String pron = '', String trans = ''}) =>
    Segment(
        id: id,
        clipId: 1,
        startMs: id * 1000,
        endMs: id * 1000 + 900,
        original: text,
        pron: pron,
        trans: trans);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  LineSentences open() {
    final lines = LineSentences(accountId: 'guest', author: '앵무');
    addTearDown(lines.dispose);
    return lines;
  }

  test('줄의 글·발음·해석을 그대로 담고, 담은 줄을 안다', () async {
    final lines = open();
    final line = _line(1, 'See you\nlater.', pron: '씨 유 레이터', trans: '나중에 봐.');
    expect(lines.savedOf(line), isNull);

    final saved = await lines.save(line, language: '영어');
    final mine = (await MySentenceStore.load('guest')).single;
    expect(saved!.id, mine.id);
    expect(mine.text, 'See you later.');
    expect(mine.pronunciation, '씨 유 레이터');
    expect(mine.translation, '나중에 봐.');
    expect(mine.language, '영어');
    expect(mine.author, '앵무');
    expect(lines.savedOf(line)!.id, mine.id);
    // 대소문자와 끝의 마침표만 다른 줄도 같은 문장이다.
    expect(lines.savedOf(_line(2, 'see you later')), isNotNull);
    expect(lines.savedOf(_line(3, 'See you soon.')), isNull);
  });

  test('이미 있는 문장은 또 담지 않고, 두 번 눌러도 하나다', () async {
    final lines = open();
    final line = _line(1, 'See you later.');
    final both = await Future.wait([
      lines.save(line, language: '영어'),
      lines.save(line, language: '영어'),
    ]);
    expect(both.nonNulls, hasLength(1));
    expect(await lines.save(_line(2, 'see you later'), language: '영어'), isNull);
    expect(await MySentenceStore.load('guest'), hasLength(1));
  });

  test('다른 곳에서 지우면 표시도 사라진다', () async {
    final lines = open();
    final line = _line(1, 'See you later.');
    final saved = await lines.save(line, language: '영어');
    await MySentenceStore.remove('guest', saved!.id);
    await pumpEventQueue();
    expect(lines.savedOf(line), isNull);
  });

  test('문장 한도보다 긴 줄은 따로 안다', () {
    expect(LineSentences.tooLong(_line(1, 'a' * 200)), isFalse);
    expect(LineSentences.tooLong(_line(1, 'a' * 201)), isTrue);
  });

  testWidgets('줄마다 책갈피가 있고, 담은 줄만 채워진다', (tester) async {
    final semantics = tester.ensureSemantics();
    final asked = <int>[], tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SegmentList(
          segments: [_line(1, 'One.'), _line(2, 'Two.'), _line(3, ' ')],
          currentIndex: 0,
          onTapItem: tapped.add,
          onSaveWord: (_) {},
          onSaveSentence: asked.add,
          isSavedSentence: (s) => s.original == 'Two.',
        ),
      ),
    ));
    expect(find.byTooltip('내 문장에 저장'), findsOneWidget);
    expect(find.byTooltip('내 문장 보기'), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
    // 글이 없는 줄에는 담을 것이 없다.
    expect(find.byTooltip('단어 저장'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('segment-save-sentence-1')));
    expect(asked, [1]);
    expect(tapped, isEmpty, reason: '줄을 누른 것이 아니다');
    semantics.dispose();
  });

  testWidgets('작은 폰에 큰 글씨여도 두 단추가 들어간다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 640), textScaler: TextScaler.linear(1.6)),
        child: Scaffold(
          body: SegmentList(
            segments: [
              Segment(
                  id: 1,
                  clipId: 1,
                  startMs: 3600000,
                  endMs: 3605000,
                  original: 'A long line that wraps on a small phone.',
                  pron: '',
                  trans: '')
            ],
            currentIndex: 0,
            onTapItem: (_) {},
            onSaveWord: (_) {},
            onSaveSentence: (_) {},
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
