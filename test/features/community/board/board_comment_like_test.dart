import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comment_item.dart';

Widget _item(Comment comment, {VoidCallback? onLike, VoidCallback? onReply}) =>
    MaterialApp(
      home: Scaffold(
        body: BoardCommentItem(
          comment: comment,
          isReply: false,
          isAuthor: false,
          isBlocked: false,
          isMyComment: false,
          isLiked: false,
          currentUser: null,
          cachedUser: null,
          onLike: onLike ?? () {},
          onReply: onReply ?? () {},
          onMore: () {},
          formatTimeAgo: (_) => '방금',
        ),
      ),
    );

Comment _comment({required int likeCount}) => Comment(
      id: 'c1',
      authorId: 'u1',
      authorNickname: '앵무',
      content: '저도 해 보고 있어요!',
      likeCount: likeCount,
    );

void main() {
  testWidgets('좋아요가 0이어도 수를 보인다', (tester) async {
    await tester.pumpWidget(_item(_comment(likeCount: 0)));
    await tester.pump();

    // 전에는 0일 때만 '좋아요'라는 글자가 나와서, 한 목록 안에서 어떤 줄은
    // 숫자고 어떤 줄은 글자였다.
    expect(find.text('0'), findsOneWidget);
    expect(find.text('좋아요'), findsNothing);
  });

  testWidgets('좋아요 수가 있으면 그 수를 보인다', (tester) async {
    await tester.pumpWidget(_item(_comment(likeCount: 4)));
    await tester.pump();

    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('그림만 있는 좋아요 단추에 이름이 있다', (tester) async {
    await tester.pumpWidget(_item(_comment(likeCount: 4)));
    await tester.pump();

    expect(find.byTooltip('좋아요'), findsOneWidget);
    expect(find.bySemanticsLabel('좋아요 4'), findsOneWidget);
    // 말풍선 이름까지 읽으면 '좋아요 4 좋아요'가 된다.
    expect(tester.getSemantics(find.bySemanticsLabel('좋아요 4')).tooltip, '');
  });

  // 전에는 `GestureDetector`라 Tab이 댓글의 좋아요와 '답글 쓰기'를 건너뛰었다
  // (손님 눈 목록 16 '레', 12-24 에뮬레이터 — 글 보기에서 Tab이 '댓글 옵션'에서
  // 댓글 칸으로 바로 넘어갔다).
  testWidgets('Tab이 좋아요와 답글 쓰기에 차례로 서고, Tab만으로는 눌리지 않는다', (tester) async {
    final did = <String>[];
    await tester.pumpWidget(_item(_comment(likeCount: 4),
        onLike: () => did.add('좋아요'), onReply: () => did.add('답글')));
    await tester.pump();

    bool on(String text) => _ringOf(tester, find.text(text)).border != null;
    // 처음 선 차례만 적는다(끝까지 가면 처음으로 돌아와 다시 선다).
    final order = <String>[];
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      if (on('4') && !order.contains('좋아요')) order.add('좋아요');
      if (on('답글 쓰기') && !order.contains('답글 쓰기')) order.add('답글 쓰기');
    }
    expect(order, ['좋아요', '답글 쓰기']);
    expect(did, isEmpty);
  });
}

BoxDecoration _ringOf(WidgetTester tester, Finder inside) => tester
    .widget<DecoratedBox>(find
        .descendant(
            of: find
                .ancestor(of: inside, matching: find.byType(KeyboardFocusRing))
                .first,
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground))
        .first)
    .decoration as BoxDecoration;
