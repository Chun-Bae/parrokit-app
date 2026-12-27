// 이름이 아주 길거나 안 보이는 사람의 글·댓글(손님 눈 목록 31 '느2').
//
// 닉네임은 15자까지지만 구글·카카오가 준 이름은 더 길 수 있다. 전에는 게시판
// 댓글과 글쓴이 줄이 이름을 줄이지 않아 화면 밖으로 밀려났다.
//
// 실행: flutter test test/features/community/long_name_layout_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comment_item.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_author_row.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';

const _long = 'Christopher Alexander Montgomery-Worthington III';
const _emoji =
    '👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦';

void main() {
  // 진짜 글꼴로 잰다. 테스트 기본 글꼴은 글자가 모두 정사각형이라 훨씬 넓다.
  setUpAll(() async {
    final loader = FontLoader('IBMPlexSansKR');
    for (final file in Directory('assets/fonts').listSync(recursive: true)) {
      if (file is File && file.path.contains('IBMPlexSansKR')) {
        loader.addFont(file.readAsBytes().then(ByteData.sublistView));
      }
    }
    await loader.load();
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: child!,
      ),
      home: Scaffold(body: child),
    ));
  }

  Widget comment(String name, {bool isAuthor = true, bool isMine = false}) =>
      BoardCommentItem(
        comment: Comment(
          id: 'c1',
          authorId: 'u1',
          authorNickname: name,
          content: '저도 해 보고 있어요!',
          replyToNickname: name,
          status: 'active',
        ),
        isReply: true,
        isAuthor: isAuthor,
        isBlocked: false,
        isMyComment: isMine,
        isLiked: false,
        currentUser: null,
        cachedUser: null,
        onLike: () {},
        onReply: () {},
        onMore: () {},
        formatTimeAgo: (_) => '방금',
      );

  Widget author(String name) => BoardPostAuthorRow(
        post: Post(
          id: 'p1',
          postType: 'board',
          category: 'free',
          snippet: '',
          title: '제목',
          content: '내용',
          authorId: 'u1',
          authorNickname: name,
        ),
        currentUser: null,
        cachedAuthor: null,
        isMe: false,
        timeAgoText: '방금',
      );

  for (final (label, name) in [('긴', _long), ('이모지', _emoji)]) {
    testWidgets('$label 이름의 댓글: 넘치지 않고 꼬리표가 보인다', (tester) async {
      await pump(tester, comment(name));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('작성자')).right, lessThanOrEqualTo(320));

      await pump(tester, comment(name, isAuthor: false, isMine: true));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('내 댓글')).right, lessThanOrEqualTo(320));
    });

    testWidgets('$label 이름의 글쓴이 줄: 넘치지 않는다', (tester) async {
      await pump(tester, author(name));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text(name)).right, lessThanOrEqualTo(320));
    });
  }

  testWidgets("보이는 글자가 없는 이름은 '알 수 없음'이라 적는다", (tester) async {
    for (final name in ['', '\u3164']) {
      await pump(tester, author(name));
      expect(find.text(commentUnknownNickname), findsOneWidget);
      await pump(tester, comment(name));
      expect(find.text(commentUnknownNickname), findsOneWidget);
    }
    expect(replyingToLabel('\u3164'), '답글 남기는 중');
  });
}
