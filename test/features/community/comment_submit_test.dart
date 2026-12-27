// 댓글을 보내는 몫(`CommentSubmit`)만 따로 본다(정리 잡 반복 363).
//
// 게시판·질문·투표 글 보기가 저마다 적던 것을 한 곳으로 모았다. 화면에서의
// 동작은 화면 테스트 셋(`board_view_screen_test`·`question_view_screen_test`·
// `vote_view_screen_test`)이 본다. 여기서는 **화면 테스트가 닿지 못하는 한
// 갈래**를 본다 - Provider가 까닭을 주지 않을 때 쓰는 말이다. 서버가 거절하면
// Provider가 늘 까닭을 채우므로, 까닭 없이 false가 오는 길(개발용 가짜 글)로
// 들어간다.
//
// 실행: flutter test test/features/community/comment_submit_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/comment_list_scroll.dart';
import 'package:parrokit/features/community/shared/presentation/comment_submit.dart';
import 'package:parrokit/features/community/shell/data/debug_fake_community.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 댓글 칸 하나와 보내기 단추 하나만 있는 화면.
class _Host extends StatefulWidget {
  const _Host({required this.postId, this.failedAsReply});

  final String postId;
  final bool? failedAsReply;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host>
    with CommentListScroll<_Host>, CommentSubmit<_Host> {
  final controller = TextEditingController();
  final focusNode = FocusNode();

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    disposeScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          TextField(controller: controller, focusNode: focusNode),
          TextButton(
            onPressed: () => submitComment(
              postId: widget.postId,
              controller: controller,
              focusNode: focusNode,
              failedAsReply: widget.failedAsReply,
            ),
            child: const Text('보내기'),
          ),
        ]),
      );
}

/// 알림 허락을 물었는지만 센다(안드로이드 점검 197번).
class _Notifications extends ChangeNotifier
    implements CommunityNotificationProvider {
  int asked = 0;

  @override
  Future<void> askAfterWrite() async => asked++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // 개발용 가짜 글에는 서버에 쓰지 않는다 - 까닭 없이 false가 온다.
  const fakePostId = '${fakePostPrefix}1';

  late CommunityProvider community;
  late _Notifications notifications;
  late FakeFirebaseFirestore firestore;

  setUp(() {
    notifications = _Notifications();
    firestore = FakeFirebaseFirestore();
    community = CommunityProvider(
      repository: CommunityRepository(firestore: firestore),
      userService: FirebaseUserService(firestore: firestore),
    );
  });

  Future<void> send(WidgetTester tester,
      {bool? failedAsReply, String postId = fakePostId}) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
        ChangeNotifierProvider<CommunityNotificationProvider>.value(
            value: notifications),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: _Host(postId: postId, failedAsReply: failedAsReply),
      ),
    ));
    await tester.enterText(find.byType(TextField), '  쓴 글 ');
    await tester.tap(find.text('보내기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  test('까닭 없이 false가 오는 길이 맞다(가짜 글)', () async {
    expect(isFakePost(fakePostId), isTrue);
    expect(
        await community.addComment(fakePostId, '글',
            authorId: 'me', authorNickname: '앵무'),
        isFalse);
    expect(community.errorMessage, isNull);
  });

  // 종을 안 여는 사람은 허락을 물을 때가 없어, 내 글에 댓글이 달려도 몰랐다.
  testWidgets('댓글이 올라가면 알림 허락을 묻고, 못 올렸으면 묻지 않는다', (tester) async {
    await send(tester);
    expect(notifications.asked, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await firestore.collection('posts').doc('p1').set({'commentCount': 0});
    await send(tester, postId: 'p1');
    expect(community.commentsOf('p1'), hasLength(1));
    expect(notifications.asked, 1);
  });

  group('Provider가 까닭을 주지 않을 때', () {
    testWidgets('댓글이면 댓글을 못 올렸다고 하고 쓴 글을 돌려준다', (tester) async {
      await send(tester);

      expect(find.text(commentSendFailedText(replying: false)), findsOneWidget);
      expect(inputText(tester), '쓴 글');
    });

    testWidgets('답글을 쓰는 중이었으면 답글을 못 올렸다고 한다', (tester) async {
      community.setReplyingTo(
          fakePostId,
          const Comment(
              id: 'c1',
              authorId: 'other',
              authorNickname: '지나가는새',
              content: '댓글'));
      await send(tester);

      expect(find.text(commentSendFailedText(replying: true)), findsOneWidget);
      expect(find.text(commentSendFailedText(replying: false)), findsNothing);
    });

    // 질문 화면이 이렇게 부른다(지금 동작, 반복 361).
    testWidgets('답글로 고정해 부르면 답글을 쓰는 중이 아니어도 답글이라 한다', (tester) async {
      await send(tester, failedAsReply: true);

      expect(find.text(commentSendFailedText(replying: true)), findsOneWidget);
      expect(find.text(commentSendFailedText(replying: false)), findsNothing);
      expect(inputText(tester), '쓴 글');
    });

    testWidgets('댓글로 고정해 부르면 답글을 쓰는 중이어도 댓글이라 한다', (tester) async {
      community.setReplyingTo(
          fakePostId,
          const Comment(
              id: 'c1',
              authorId: 'other',
              authorNickname: '지나가는새',
              content: '댓글'));
      await send(tester, failedAsReply: false);

      expect(find.text(commentSendFailedText(replying: false)), findsOneWidget);
    });
  });
}
