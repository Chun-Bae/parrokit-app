// 게시판 글 머리의 '(고침)' 표시(정리 잡 반복 911).
//
// 화면 안 한 줄이었고 그 줄을 보는 테스트가 없어서 `editHistory.isNotEmpty`를
// 뒤집어도 통과했다 - 그러면 고친 글에는 표시가 없고 안 고친 글에 '(고침)'이
// 붙는다. 줄을 `boardPostTimeLabel`로 그대로 떼어 화면 없이 본다.
//
// 실행: flutter test test/features/community/board/board_post_time_label_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/board/presentation/board_view_screen.dart';

Post _post({List<DateTime> edits = const []}) => Post(
      id: 'p1',
      postType: 'board',
      category: 'free',
      title: 't',
      content: 'c',
      authorId: 'a',
      authorNickname: 'n',
      snippet: 's',
      createdAt: DateTime(2026, 12, 10, 9),
      editHistory: edits,
    );

void main() {
  final now = DateTime(2026, 12, 10, 12);

  test('안 고친 글은 시각만, 고친 글은 (고침)을 붙인다', () {
    final plain = boardPostTimeLabel(_post(), now: now);
    expect(plain, isNot(contains('(고침)')));
    expect(
        boardPostTimeLabel(_post(edits: [DateTime(2026, 12, 10, 10)]),
            now: now),
        '$plain (고침)');
  });

  test('글 화면이 이 줄을 쓴다', () {
    final screen =
        File('lib/features/community/board/presentation/board_view_screen.dart')
            .readAsStringSync();
    expect(screen, contains('timeAgoText: boardPostTimeLabel(post)'));
  });
}
