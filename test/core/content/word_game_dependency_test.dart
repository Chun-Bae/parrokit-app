// 단어 게임이 기대는 두 파일에서, 갈림길을 망가뜨려 보니 묶이지 않았던 자리들
// (2026-12-11).
//
// - `word_base_form.dart`: 영어 낱말의 원형을 짐작한다. 예문 빈칸 채우기가 이것으로
//   꼴 바뀐 낱말(running → run)을 찾는다. 잘못 짐작하면 엉뚱한 낱말이 비워진다.
// - `word_grade.dart`: 복습 기록에서 등급을 정한다. 게임 목록의 등급 조건이 이것에
//   기댄다.
//
// - `notice_state.dart`: 시트 안에 알림을 띄우고 잠시 뒤 거둔다. 게임 목록과 게임
//   화면이 쓴다.
//
// 실행: flutter test test/core/content/word_game_dependency_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_base_form.dart';
import 'package:parrokit/core/content/word_grade.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';

class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with NoticeState {
  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Text(notice ?? '', textDirection: TextDirection.ltr);
}

void main() {
  group('원형 짐작', () {
    test('여러 낱말로 된 말은 끝이 -s여도 짐작하지 않는다', () {
      expect(guessBaseForms('ice creams'), isEmpty);
      expect(guessBaseForms('gives up on things'), isEmpty);
    });

    test('-es는 s·x·z·ch·sh 뒤가 아니면 떼지 않는다(makes를 mak으로 자르지 않는다)', () {
      expect(guessBaseForms('makes'), ['make']);
      expect(guessBaseForms('takes'), ['take']);
      expect(guessBaseForms('boxes'), contains('box'));
    });

    test('-us로 끝나는 말은 복수로 보지 않는다', () {
      expect(guessBaseForms('bonus'), isEmpty);
      expect(guessBaseForms('status'), isEmpty);
    });

    test('모음이 겹친 것은 줄이지 않는다(seeing을 se로 보지 않는다)', () {
      expect(guessBaseForms('seeing'), isNot(contains('se')));
      expect(guessBaseForms('seeing'), contains('see'));
      expect(guessBaseForms('booing'), isNot(contains('bo')));
    });

    test('떼고 나면 한 글자뿐인 낱말에도 터지지 않고, 한 글자 후보는 내지 않는다', () {
      for (final word in ['king', 'sing', 'ring', 'used', 'aged', 'bing']) {
        final forms = guessBaseForms(word);
        expect(forms.every((form) => form.length >= 2), isTrue,
            reason: '$word → $forms');
      }
      expect(guessBaseForms('king'), isNot(contains('k')));
    });
  });

  // 소리를 낼 수 없다는 알림은 준비가 끝난 뒤에 온다. 그 사이에 시트를 닫았으면
  // 알림을 띄울 화면이 없다.
  testWidgets('시트 안 알림: 화면이 닫힌 뒤에 알림이 와도 터지지 않고, 타이머도 남기지 않는다', (tester) async {
    await tester.pumpWidget(const _Host());
    final state = tester.state<_HostState>(find.byType(_Host));
    state.showNotice('먼저 뜬 알림');
    await tester.pump();
    expect(find.text('먼저 뜬 알림'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    state.showNotice('닫힌 뒤에 온 알림');
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(state.noticeTimer?.isActive ?? false, isFalse,
        reason: '닫힌 화면을 위한 타이머를 새로 걸지 않는다');
  });

  group('단어 등급', () {
    test('단계가 0보다 작게 적힌 기록도 Lv.1로 읽고 터지지 않는다', () {
      final grade = wordGradeOf(const WordReview(step: -3));
      expect(grade.level, 1);
      expect(grade.streak, 0);
      expect(grade.name, wordGradeOf(null).name);
      expect(wordGradeHint(grade), wordGradeHint(wordGradeOf(null)));
    });
  });
}
