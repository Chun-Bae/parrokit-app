// 답글을 쓰는 중이면 입력줄도 '답글'이라고 불러야 한다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';

const _submitPath =
    'lib/features/community/shared/presentation/comment_submit.dart';

String _code(String path) => File(path)
    .readAsStringSync()
    .split('\n')
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  test('댓글과 답글을 구분해 부른다', () {
    expect(commentInputHint(replying: false), '댓글을 남겨 보세요');
    expect(commentInputHint(replying: true), '답글을 남겨 보세요');
    expect(commentSendTooltip(replying: false), '댓글 보내기');
    expect(commentSendTooltip(replying: true), '답글 보내기');
  });

  test('답글 대상 안내는 띄어쓰기까지 한 가지로 적는다', () {
    expect(replyingToLabel('봄배'), '봄배님에게 답글 남기는 중');
    // 예전에는 투표 화면만 '봄배 님에게'처럼 띄어 썼다.
    expect(replyingToLabel('봄배'), isNot(contains(' 님에게')));
  });

  test('게시판·투표 입력줄이 같은 글을 쓴다', () {
    const paths = [
      'lib/features/community/board/presentation/widgets/board_comment_input_bar.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ];
    for (final path in paths) {
      final code = _code(path);
      expect(code, contains('commentInputHint('), reason: path);
      expect(code, contains('commentSendTooltip('), reason: path);
      expect(code, contains('replyingToLabel('), reason: path);
      // 같은 말을 손으로 또 적지 않는다.
      expect(code, isNot(contains("hintText: '댓글을 남겨 보세요'")), reason: path);
      expect(code, isNot(contains('답글 남기는 중\'')), reason: path);
    }
  });

  // 질문 화면은 입력칸 안내가 '답변'이라 위 묶음에 못 들어가지만, 답글 대상
  // 안내는 같은 글이다. 여기만 손으로 적혀 있었다(정리 잡 반복 361).
  test('질문 화면도 답글 대상 안내를 같은 곳에서 가져온다', () {
    final code = _code(
        'lib/features/community/question/presentation/question_view_screen.dart');
    expect('replyingToLabel('.allMatches(code).length, 1);
    expect(code, isNot(contains('답글 남기는 중')));
  });

  test('못 올렸을 때 알리는 말도 댓글·답글을 가린다(5차 398)', () {
    expect(commentSendFailedText(replying: false), '댓글을 올리지 못했어요. 다시 해 주세요.');
    expect(commentSendFailedText(replying: true), '답글을 올리지 못했어요. 다시 해 주세요.');
  });

  test('세 화면이 같은 실패 안내와 같은 이름 기본값을 쓴다(5차 398)', () {
    const paths = [
      'lib/features/community/board/presentation/board_view_screen.dart',
      'lib/features/community/question/presentation/question_view_screen.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ];
    // 보내는 길은 CommentSubmit 한 곳이다(정리 잡 반복 363). 실패 안내와
    // 이름 기본값도 거기서 정한다. 전에는 세 화면이 저마다 적었다.
    final submit = _code(_submitPath);
    expect(submit, contains('commentSendFailedText('));
    expect(submit, contains('commentUnknownNickname'));
    for (final path in paths) {
      final code = _code(path);
      // 화면의 `_submitComment(`은 세지 않는다 - 공용 것을 부른 횟수만 본다.
      expect(RegExp(r'(?<![_\w])submitComment\(').allMatches(code).length, 1,
          reason: path);
      // 보내는 길을 손으로 다시 적지 않는다.
      expect(code, isNot(contains('addComment(')), reason: path);
      expect(code, isNot(contains('commentUnknownNickname')), reason: path);
      expect(code, isNot(contains('commentSendFailedText(')), reason: path);
      // 화면마다 손으로 적던 말들. '댓글 등록 실패'는 내부 말이었다.
      expect(code, isNot(contains("'댓글 등록 실패'")), reason: path);
      expect(code, isNot(contains("?? '익명'")), reason: path);
      // 닉네임이 없다고 이름 없이 올리지 않는다.
      expect(code, isNot(contains("displayName ?? ''")), reason: path);
    }
  });

  test('답글을 쓰는 중이었는지 보내기 전에 잡아 둔다', () {
    // 성공하면 provider가 답글 대상을 지운다. 그 뒤에 물으면 늘 '댓글'이다.
    final code = _code(_submitPath);
    final captured = code.indexOf('provider.replyingToIn(postId) != null');
    final sent = code.indexOf('await provider.addComment(');
    expect(captured, greaterThan(0));
    expect(sent, greaterThan(captured), reason: '보내기 전에 잡는다');
    expect(code, isNot(contains('commentSendFailedText(replying: false)')));
    // 질문 화면만 '답글'로 고정해 넘긴다(지금 동작, 반복 361).
    expect(
        _code(
            'lib/features/community/question/presentation/question_view_screen.dart'),
        contains('failedAsReply: true'));
    for (final path in [
      'lib/features/community/board/presentation/board_view_screen.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ]) {
      expect(_code(path), isNot(contains('failedAsReply')), reason: path);
    }
  });

  // 글을 쓰는 세 화면도 같은 이름을 쓴다(2026-12-04 사용자 결정). 전에는
  // 투표·질문 글만 '익명'이었다.
  test('글쓰기 셋도 닉네임이 없으면 같은 이름으로 올린다', () {
    const writers = [
      'lib/features/community/board/presentation/board_write_screen.dart',
      'lib/features/community/question/presentation/question_write_screen.dart',
      'lib/features/community/vote/presentation/vote_write_screen.dart',
    ];
    for (final path in writers) {
      final code = _code(path);
      expect(code, contains('displayName ?? commentUnknownNickname'),
          reason: path);
      expect(code, isNot(contains("?? '익명'")), reason: path);
      expect(code, isNot(contains("?? '알 수 없음'")), reason: path);
    }
  });
}
