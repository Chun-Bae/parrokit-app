// 올리는 중에 또 눌러도 두 번 올라가지 않는지(6차 반복 87).
//
// 글쓰기 셋을 맞대 보니 **게시판만 막는 길이 둘 다 없었다.**
//
// - 질문: `if (!_isValid || _isSubmitting) return;` + 꺼진 단추
// - 투표: `onPressed: isLoading ? null : _submitVote`
// - 게시판: 단추는 `_canComplete`(빈 칸만 본다)로만 켜지고, `_submitPost`에도
//   다시 눌림을 막는 자리가 없었다. 돌림표만 보여 주고 **눌리게 두었다.**
//
// 사진이 붙은 글은 올리는 동안이 몇 초라 창이 넓다. 두 번 누르면 같은 글이
// 두 개 올라가고, 사용자가 하나를 지워야 한다.
//
// 실행: flutter test test/features/community/write_double_tap_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String squish(String path) =>
      File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

  /// 주석을 걷어 낸 본문. 주석이 옛 모양을 적어 두고 있어서, 그대로 찾으면
  /// 늘 걸린다(반복 85·86에서 두 번 겪었다).
  String live(String path) => File(path)
      .readAsStringSync()
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n')
      .replaceAll(RegExp(r'\s+'), ' ');

  test('게시판 단추가 올리는 중에는 꺼진다', () {
    final source = live(
        'lib/features/community/board/presentation/board_write_screen.dart');
    expect(
        source,
        contains('final busy = _isChecking || '
            'context.watch<CommunityProvider>().isLoading;'),
        reason: '단추가 올리는 중을 보지 않는다');
    final at = source.indexOf('onPressed: busy');
    expect(at, greaterThan(0), reason: '단추가 올리는 중을 보지 않는다');
    // 그 바로 뒤가 null이어야 한다. 돌림표만 바꾸고 끝내면 안 된다.
    expect(source.substring(at, at + 120), contains('? null'));
  });

  test('게시판 올리기가 다시 눌림을 막는다', () {
    final source = live(
        'lib/features/community/board/presentation/board_write_screen.dart');
    final at = source.indexOf('Future<void> _submitPost() async {');
    expect(at, greaterThan(0));
    final head = source.substring(at, at + 200);
    expect(
        head,
        contains('if (_isChecking || '
            'context.read<CommunityProvider>().isLoading) return;'),
        reason: '단추만 막으면, 눌린 뒤 올라온 두 번째 탭이 그대로 들어온다');
  });

  // 셋이 같은 결이어야 한다. 하나만 빠뜨리면 그 화면에서만 두 번 올라간다.
  test('글쓰기 셋 다 막는 길이 있다', () {
    final board = live(
        'lib/features/community/board/presentation/board_write_screen.dart');
    final vote = live(
        'lib/features/community/vote/presentation/vote_write_screen.dart');
    final question = live(
        'lib/features/community/question/presentation/question_write_screen.dart');

    // 게시판·투표는 provider의 isLoading을, 질문은 제 플래그를 본다.
    expect(board, contains('busy ? null'));
    expect(vote, contains('isLoading ? null'));
    expect(question, contains('_isSubmitting'));

    // 손잡이 안에서도 한 번 더 막는다.
    expect(board, contains('isLoading) return;'));
    expect(question, contains('_isSubmitting) return;'));
  });

  // 투표는 단추만 막는다. 그 전제가 깨지면(단추 조건이 빠지면) 알도록 둔다.
  test('투표 단추가 올리는 중을 본다', () {
    final vote = squish(
        'lib/features/community/vote/presentation/vote_write_screen.dart');
    final at = vote.indexOf('onPressed: isLoading');
    expect(at, greaterThan(0));
    expect(vote.substring(at, at + 60), contains('? null'));
  });
}
