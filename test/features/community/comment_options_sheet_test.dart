// 댓글 옵션 시트: 누가 무엇을 할 수 있는지, 고치기·지우기가 무엇을 부르는지
// (정리 잡 반복 341).
//
// `comment_options_sheet.dart`는 게시판·투표·질문이 같이 쓰는 한 곳인데
// (6차 반복 92) 테스트는 글자만 봤고(`comment_edit_test`·
// `community_delete_confirm_test`) 이 파일은 한 줄도 돌지 않았다(31줄).
// 깨지면 조용하다 - 남의 댓글에 '지우기'가 뜨거나, 취소했는데 지워지거나,
// 못 고쳤는데 '고쳤어요'라고 한다.
//
// 실행: flutter test test/features/community/comment_options_sheet_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_options_sheet.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버를 부르지 않고 받은 것만 적는 가짜 저장소. 화면 상태는 진짜
/// `CommunityProvider`가 든다(지우기·고치기는 그 확장 메서드라 가짜로 못 바꾼다).
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final calls = <String>[];
  bool succeed = true;

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    calls.add('delete $postId $commentId');
    if (!succeed) throw StateError('서버 실패');
  }

  @override
  Future<void> updateComment(
      String postId, String commentId, String content) async {
    calls.add('update $postId $commentId "$content"');
    if (!succeed) throw StateError('서버 실패');
  }
}

Comment _comment({
  String author = 'me',
  String status = 'active',
  String? parentId,
}) =>
    Comment(
      id: 'c1',
      authorId: author,
      authorNickname: '앵무',
      content: '원래 글',
      status: status,
      parentId: parentId,
    );

void main() {
  late _User user;
  late _Repo community;
  late CommunityProvider provider;

  setUp(() {
    user = _User();
    community = _Repo();
    provider = CommunityProvider(
      repository: community,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 댓글의 더보기를 누른 데까지.
  Future<void> openSheet(WidgetTester tester, Comment comment) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: provider),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCommentOptionsSheet(
                  context: context, postId: 'p1', comment: comment),
              child: const Text('더보기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('더보기'));
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('누가 무엇을 할 수 있나', () {
    testWidgets('내 댓글: 고치기·지우기만', (tester) async {
      await openSheet(tester, _comment());
      expect(find.text('고치기'), findsOneWidget);
      expect(find.text('지우기'), findsOneWidget);
      expect(find.text('차단'), findsNothing);
      expect(find.text('신고'), findsNothing);
      expect(find.text('닫기'), findsOneWidget);
      // 글 옵션과 같은 차례다 - 수정이 지우기 위.
      expect(tester.getTopLeft(find.text('고치기')).dy,
          lessThan(tester.getTopLeft(find.text('지우기')).dy));
    });

    testWidgets('남의 댓글: 차단·신고만', (tester) async {
      await openSheet(tester, _comment(author: 'them'));
      expect(find.text('차단'), findsOneWidget);
      expect(find.text('신고'), findsOneWidget);
      expect(find.text('고치기'), findsNothing);
      expect(find.text('지우기'), findsNothing);
    });

    // 로그인하지 않았으면 내 댓글일 수 없다.
    testWidgets('로그인하지 않았으면 남의 댓글로 본다', (tester) async {
      user.user = null;
      await openSheet(tester, _comment());
      expect(find.text('고치기'), findsNothing);
      expect(find.text('지우기'), findsNothing);
      expect(find.text('신고'), findsOneWidget);
    });

    // 고치면 '지운 댓글이에요' 자리에 글이 되살아난다(5차 399).
    testWidgets('지운 댓글에는 아무것도 열지 않는다', (tester) async {
      await openSheet(tester, _comment(status: 'deleted'));
      expect(find.text('닫기'), findsNothing);
      expect(find.text('고치기'), findsNothing);
    });

    testWidgets('닫기를 누르면 닫히고 아무 일도 없다', (tester) async {
      await openSheet(tester, _comment());
      await tapRow(tester, '닫기');
      expect(find.text('고치기'), findsNothing);
      expect(community.calls, isEmpty);
    });
  });

  group('지우기', () {
    testWidgets('되돌릴 수 없다고 묻고, 취소하면 지우지 않는다', (tester) async {
      await openSheet(tester, _comment());
      await tapRow(tester, '지우기');
      expect(
          find.byKey(const ValueKey('delete-comment-confirm')), findsOneWidget);
      expect(find.text('이 댓글을 지울까요?\n지우면 되돌릴 수 없어요.'), findsOneWidget);
      expect(community.calls, isEmpty, reason: '묻기만 했다');

      await tapRow(tester, '취소');
      expect(community.calls, isEmpty);
      expect(find.text(commentDeletedMessage), findsNothing);
    });

    testWidgets('지우기를 누르면 그 글의 그 댓글을 한 번 지우고 알린다', (tester) async {
      await openSheet(tester, _comment());
      await tapRow(tester, '지우기');
      await tester.tap(find.byKey(const ValueKey('delete-comment-confirm-ok')));
      await tester.pumpAndSettle();

      expect(community.calls, ['delete p1 c1']);
      expect(find.text(commentDeletedMessage), findsOneWidget);
    });

    testWidgets('못 지웠으면 지웠다고 하지 않는다', (tester) async {
      community.succeed = false;
      await openSheet(tester, _comment());
      await tapRow(tester, '지우기');
      await tester.tap(find.byKey(const ValueKey('delete-comment-confirm-ok')));
      await tester.pumpAndSettle();

      expect(find.text(deleteFailedMessage), findsOneWidget);
      expect(find.text(commentDeletedMessage), findsNothing);
    });
  });

  group('고치기', () {
    Future<void> editTo(WidgetTester tester, String text) async {
      await tester.enterText(
          find.byKey(const ValueKey('comment-edit-input')), text);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('comment-edit-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('지금 글을 채워서 열고, 고친 글을 그 댓글에 적고 알린다', (tester) async {
      await openSheet(tester, _comment());
      await tapRow(tester, '고치기');
      expect(find.text('댓글 고치기'), findsOneWidget);
      expect(find.widgetWithText(TextField, '원래 글'), findsOneWidget);

      await editTo(tester, '  고친 글  ');

      expect(community.calls, ['update p1 c1 "고친 글"']);
      expect(find.text(commentEditedMessage), findsOneWidget);
    });

    testWidgets('답글이면 답글이라고 부른다', (tester) async {
      await openSheet(tester, _comment(parentId: 'c0'));
      await tapRow(tester, '고치기');
      expect(find.text('답글 고치기'), findsOneWidget);
    });

    testWidgets('취소하면 고치지 않는다', (tester) async {
      await openSheet(tester, _comment());
      await tapRow(tester, '고치기');
      await tapRow(tester, '취소');
      expect(community.calls, isEmpty);
      expect(find.text(commentEditedMessage), findsNothing);
    });

    testWidgets('못 고쳤으면 고쳤다고 하지 않는다', (tester) async {
      community.succeed = false;
      await openSheet(tester, _comment());
      await tapRow(tester, '고치기');
      await editTo(tester, '고친 글');

      expect(find.text(commentEditFailedMessage), findsOneWidget);
      expect(find.text(commentEditedMessage), findsNothing);
    });
  });
}
