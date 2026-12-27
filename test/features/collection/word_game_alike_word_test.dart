// 스펠링 쓰기에서 뜻이 비슷한 다른 단어를 적은 사람(손님 눈 목록 25 '저2',
// 12-25). '큰'을 보고 large를 적으면 틀렸다고 하고 오늘 복습에 올렸다. 이제는
// 매기지 않고, 다른 단어라고 알리며 첫 글자를 보인다.
//
// 실행: flutter test test/features/collection/word_game_alike_word_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

void main() {
  final input = find.byKey(const ValueKey('word-game-input'));
  final next = find.byKey(const ValueKey('word-game-next'));
  final hint = find.byKey(const ValueKey('word-game-letter-hint'));
  final notice = find.text('뜻이 비슷한 다른 단어예요');

  testWidgets('틀렸다고 하지 않고 다시 적게 한다', (tester) async {
    final wrong = <String>[];
    final played = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: WordTypingSheet(
          title: '스펠링 쓰기',
          questions: const [
            WordTypingQuestion(
                wordId: 'big',
                prompt: '큰',
                answer: 'big',
                say: 'big',
                alike: ['large']),
            WordTypingQuestion(wordId: 'b', prompt: '강', answer: 'river'),
          ],
          inputHint: '단어를 적어요',
          spelling: true,
          onPlayed: played.add,
          onWrongAnswer: wrong.add,
        ),
      ),
    ));
    bool shown() =>
        notice.evaluate().isNotEmpty &&
        tester
                .widget<Opacity>(
                    find.ancestor(of: notice, matching: find.byType(Opacity)))
                .opacity ==
            1;

    expect(hint, findsNothing);
    await tester.enterText(input, 'large');
    await tester.pump();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(shown(), isTrue);
    expect(hint, findsOneWidget, reason: '첫 글자로 어느 단어인지 가린다');
    expect(find.text('확인'), findsOneWidget, reason: '아직 매기지 않았다');
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing,
        reason: '들려주면 답이 들린다');
    expect(
        tester
            .widget<TextField>(input)
            .controller!
            .selection
            .textInside('large'),
        'large',
        reason: '바로 적으면 바뀐다');
    expect(wrong, isEmpty);
    expect(played, isEmpty);

    await tester.enterText(input, 'bi');
    await tester.pump();
    expect(shown(), isFalse, reason: '고쳐 적으면 알림이 사라진다');

    await tester.enterText(input, 'big');
    await tester.pump();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('맞았어요!'), findsOneWidget);
    expect(played, ['big']);
    expect(wrong, isEmpty);

    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(hint, findsNothing, reason: '다음 문제의 첫 글자는 가린다');
    expect(shown(), isFalse);
  });

  testWidgets('비슷한 단어만 떠오르면 모르겠어요로 넘어간다', (tester) async {
    final wrong = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: WordTypingSheet(
          title: '스펠링 쓰기',
          questions: const [
            WordTypingQuestion(
                wordId: 'big', prompt: '큰', answer: 'big', alike: ['large']),
          ],
          inputHint: '단어를 적어요',
          spelling: true,
          onWrongAnswer: wrong.add,
        ),
      ),
    ));
    await tester.enterText(input, 'large');
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(wrong, isEmpty);
    }
    await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
    await tester.pumpAndSettle();
    expect(find.text('정답은 big'), findsOneWidget);
    expect(wrong, ['big']);
  });
}
