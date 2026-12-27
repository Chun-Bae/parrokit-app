// 클립의 자막 줄에서 모르는 단어를 골라 내 단어로 담는다(손님 눈 목록 35 '키2',
// 12-26).
//
// 전에는 쇼츠나 클립을 보다 모르는 단어를 만나도 담을 길이 없었다. 외워 두었다가
// 보관함에서 손으로 적어야 했다.
//
// 실행: flutter test test/features/collection/clip_player/line_words_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_split.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/line_words_sheet.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/segment_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, String text,
      {String translation = '', String language = '영어'}) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: context,
              builder: (_) => LineWordsSheet(
                accountId: 'me',
                language: language,
                text: text,
                translation: translation,
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('단어를 고르면 그 줄이 예문으로 붙어 내 단어에 담긴다', (tester) async {
    await open(tester, 'We missed the last train.', translation: '막차를 놓쳤어요.');
    await tester.tap(find.byKey(const ValueKey('pick-word-missed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('same-word-add-new')));
    await tester.pumpAndSettle();
    // 낱말과 예문은 이미 적혀 있다. 뜻만 적으면 된다.
    expect(find.widgetWithText(TextField, 'missed'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('word-meaning')), '놓치다');
    await tester.pump();
    final save = find.byKey(const ValueKey('save-word'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final word = (await MyWordStore.loadFor('me', '영어')).single;
    expect(word.word, 'missed');
    expect(word.examples.single.text, 'We missed the last train.');
    expect(word.examples.single.translation, '막차를 놓쳤어요.');
    // 창은 그대로 있고(또 고를 수 있다) 담은 낱말에 체크가 붙는다.
    expect(find.byKey(const ValueKey('line-words-notice')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('pick-word-saved-missed')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // 띄어쓰기가 없는 말은 폰이 나눈다. 전에는 줄이 통째로 한 낱말이었다.
  testWidgets('일본어 줄도 낱말마다 고를 수 있다', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        wordSplitChannel, (_) async => ['映画', 'を', '見', 'まし', 'た', '。']);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(wordSplitChannel, null));
    await open(tester, '映画を見ました。', language: '일본어');
    expect(find.byKey(const ValueKey('pick-word-映画')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-word-見ました')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-word-映画を見ました')), findsNothing);
  });

  testWidgets('한 낱말뿐인 줄도 그 낱말을 고를 수 있다', (tester) async {
    await open(tester, 'Wait');
    expect(find.byKey(const ValueKey('pick-word-Wait')), findsOneWidget);
  });

  testWidgets('긴 줄은 끝의 낱말까지 고를 수 있다', (tester) async {
    await open(tester, [for (var i = 1; i <= 20; i++) 'word$i'].join(' '));
    expect(find.byKey(const ValueKey('pick-word-word20')), findsOneWidget);
  });

  testWidgets("줄마다 '단어 저장'이 있고, 누르면 재생하지 않고 그 줄을 고른다", (tester) async {
    Segment line(int i, String text) => Segment(
        id: i,
        clipId: 1,
        startMs: i * 1000,
        endMs: i * 1000 + 900,
        original: text,
        pron: '',
        trans: '');
    final played = <int>[], saved = <int>[];
    Widget list({ValueChanged<int>? onSaveWord}) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SegmentList(
              segments: [line(0, 'One two'), line(1, ' '), line(2, 'Three')],
              currentIndex: 0,
              onTapItem: played.add,
              onSaveWord: onSaveWord,
            ),
          ),
        );
    await tester.pumpWidget(list(onSaveWord: saved.add));
    // 원문이 빈 줄에는 고를 것이 없다.
    expect(find.byTooltip('단어 저장'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('segment-save-word-2')));
    expect([
      saved,
      played
    ], [
      [2],
      <int>[]
    ]);

    await tester.pumpWidget(list());
    expect(find.byTooltip('단어 저장'), findsNothing);
  });
}
