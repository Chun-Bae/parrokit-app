// 예문을 만드는 중에 단어 창을 닫으면 묻는다(사용자 제보 2026-12-28).
//
// "예문 추가 버튼 서비스 이용할 때 이거 바텀시트라서 내리면 예문 채워진거 그대로
// 무효처리 되는데". 채워진 뒤에 닫으면 '쓰던 내용을 버릴까요?'를 묻지만(12-25),
// 만드는 **중**에는 아직 달라진 칸이 없어 묻지 않고 닫혔다. 하루 횟수나 패롯은
// 쓰였는데 받은 예문은 닫힌 창과 함께 사라졌다.
//
// 실행: flutter test test/features/collection/word_fill_leave_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SlowAssist implements SentenceAssist {
  final answer = Completer<WordSuggestion>();

  @override
  int? get dailyLimit => 3;
  @override
  int? get remainingToday => 3;
  @override
  int? get exampleDailyLimit => 10;
  @override
  int? get examplesRemainingToday => 10;
  @override
  int? get assistCredits => null;
  @override
  int? get exampleCredits => null;
  @override
  int? get maxExamplesPerWord => 3;
  @override
  Future<void> refreshUsage() async {}
  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      const SentenceSuggestion();
  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      const SentenceComplete();
  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) =>
      answer.future;
}

Future<_SlowAssist> _openAndFill(WidgetTester tester) async {
  tester.view.physicalSize = const Size(440, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await MyWordStore.add('guest', language: '영어', word: 'pen', meaning: '펜');
  final word = (await MyWordStore.loadFor('guest', '영어')).single;
  final assist = _SlowAssist();
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: SingleChildScrollView(
                child: WordEditSheet(
                    word: word, accountId: 'guest', assist: assist),
              ),
            ),
          )),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  final fill = find.byKey(const ValueKey('edit-word-fill-examples'));
  await tester.ensureVisible(fill);
  await tester.tap(fill);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('example-count-1')));
  // 답이 아직 안 왔다. 도는 그림이 있어 pumpAndSettle은 끝나지 않는다.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return assist;
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('예문을 만드는 중에 닫으려 하면 묻고, 기다리면 예문이 채워진다', (tester) async {
    final assist = await _openAndFill(tester);

    await _back(tester);
    expect(find.text('채우는 중이에요'), findsOneWidget);
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('fill-wait')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('단어 고치기'), findsOneWidget);

    assist.answer.complete(const WordSuggestion(examples: [
      SuggestedExample(text: 'I lost my pen.', translation: '펜을 잃어버렸어요.'),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('I lost my pen.'), findsOneWidget);

    // 채워진 뒤에는 달라진 칸이 있으므로 전처럼 버릴지 묻는다.
    await _back(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.text('I lost my pen.'), findsOneWidget);
  });

  testWidgets('만드는 중에 나가기를 고르면 닫힌다', (tester) async {
    final assist = await _openAndFill(tester);
    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('fill-leave')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('단어 고치기'), findsNothing);
    // 늦게 온 답은 닫힌 창에 닿지 않고 조용히 끝난다.
    assist.answer.complete(const WordSuggestion());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('단어 추가·단어 고치기·문장 고치기 창이 채우는 중인지 알린다', () {
    const dir = 'lib/features/collection/shell/presentation/widgets';
    for (final (file, flag) in [
      ('$dir/word_edit_sheet.dart', 'filling: _filling || _fillingExamples'),
      (
        '$dir/word_collection_preview.dart',
        'filling: filling || fillingExamples'
      ),
      ('$dir/sentence_collection_preview.dart', 'filling: _filling'),
    ]) {
      expect(File(file).readAsStringSync(), contains(flag), reason: file);
    }
  });
}
