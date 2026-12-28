// 게시판 글 보기 화면에서 댓글을 보내고 공감·스크랩·좋아요를 누르면(정리 잡 반복 360).
//
// Provider와 저장소의 쓰기는 따로 묶여 있지만(`community_comment_writes_test` 등) 이
// 화면(116줄)과 댓글 목록(42줄)은 한 줄도 돌지 않았다. 화면이 잘못 이으면
// - 답글인데 댓글로 올라가거나, 다른 글에 달린다
// - 못 올렸는데 쓴 글이 사라져 다시 쳐야 한다
// - 로그인하지 않은 사람이 눌러 빈 uid로 서버에 간다
//
// 실행: flutter test test/features/community/board/board_view_screen_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/board/presentation/board_view_screen.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comment_input_bar.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_reply_button.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(
      id: 'me', displayName: '앵무', photoUrl: 'https://example.com/me.png');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버로 가는 부름을 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 서버에 있는 글. 비우면 '없는 글'이다.
  Post? post = _post();
  List<Comment> comments = [];

  final calls = <String>[];
  final added = <(String, Comment)>[];

  /// 다음 댓글 올리기가 던질 것. null이면 올라간다.
  Object? failure;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      const PostPage(posts: [], lastDocument: null, hasMore: false);

  @override
  Future<Post?> getPostById(String postId) async {
    calls.add('post $postId');
    final error = postFailure;
    if (error != null) throw error;
    return post;
  }

  Object? postFailure;
  Object? commentsFailure;

  @override
  Future<List<Comment>> getComments(String postId) async {
    calls.add('comments $postId');
    final error = commentsFailure;
    if (error != null) throw error;
    return comments;
  }

  @override
  Future<Set<String>> getLikedCommentIds(String userId) async => {};

  @override
  Future<Map<String, bool>> getUserPostActions(
          String postId, String userId) async =>
      {'isLiked': false, 'isScrapped': false};

  @override
  Future<void> incrementViewCount(String postId) async =>
      calls.add('view $postId');

  @override
  Future<void> toggleLike(String postId, String userId, bool isLiked) async =>
      calls.add('like $postId $userId $isLiked');

  @override
  Future<void> toggleScrap(
          String postId, String userId, bool isScrapped) async =>
      calls.add('scrap $postId $userId $isScrapped');

  @override
  Future<void> toggleCommentLike(
          String postId, String commentId, String userId, bool isLiked) async =>
      calls.add('comment-like $postId $commentId $userId $isLiked');

  @override
  Future<Comment> addComment(String postId, Comment comment) async {
    added.add((postId, comment));
    final error = failure;
    if (error != null) throw error;
    return comment.copyWith(id: 'new${added.length}');
  }
}

class _Images extends CommunityImageService {
  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async {}
}

Post _post() => Post(
      id: 'p1',
      postType: 'board',
      category: '꿀팁',
      title: '쉐도잉 이렇게 해요',
      content: '하루 십 분씩 따라 말해요',
      snippet: '하루 십 분씩',
      authorId: 'writer',
      authorNickname: '글쓴이',
      likeCount: 3,
      commentCount: 1,
    );

Comment _comment(String id, {String author = 'other', int likes = 0}) =>
    Comment(
      id: id,
      authorId: author,
      authorNickname: author == 'writer' ? '글쓴이' : '지나가는새',
      content: '댓글 $id',
      postId: 'p1',
      likeCount: likes,
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = _User();
    repo = _Repo()..comments = [_comment('c1', likes: 2)];
    community = CommunityProvider(
      repository: repo,
      imageService: _Images(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 게시판 목록에서 글을 눌러 들어온 꼴. 다 읽을 때까지 넘긴다.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const BoardViewScreen(postId: 'p1'),
      ),
    ));
    // 조회수는 SharedPreferences를 거쳐 진짜 비동기로 끝난다.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          repo.calls.any((c) => c.startsWith('view') || repo.post == null)) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await settle(tester);
  }

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  String? inputHint(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText;

  group('열면', () {
    testWidgets('글과 댓글을 읽어 보여 주고 조회수를 한 번 올린다', (tester) async {
      await open(tester);

      expect(find.text('게시판'), findsOneWidget);
      expect(find.text('쉐도잉 이렇게 해요'), findsOneWidget);
      expect(find.text('하루 십 분씩 따라 말해요'), findsOneWidget);
      expect(find.text('댓글 1'), findsOneWidget);
      expect(find.text('댓글 c1'), findsOneWidget);
      expect(find.text('공감 3'), findsOneWidget);
      expect(find.byType(BoardCommentInputBar), findsOneWidget);
      expect(inputHint(tester), commentInputHint(replying: false));

      expect(repo.calls.where((c) => c == 'post p1'), hasLength(1));
      expect(repo.calls.where((c) => c == 'comments p1'), hasLength(1));
      expect(repo.calls.where((c) => c == 'view p1'), hasLength(1));
    });

    testWidgets('답글은 제 댓글 바로 아래에 놓인다', (tester) async {
      repo.comments = [
        _comment('c1'),
        _comment('c2'),
        _comment('r1').copyWith(parentId: 'c1'),
      ];
      await open(tester);

      expect(find.text('댓글 3'), findsOneWidget);
      double top(String id) => tester.getTopLeft(find.text('댓글 $id')).dy;
      // 서버 차례는 c1, c2, r1이지만 r1은 c1 밑으로 간다.
      expect(top('c1'), lessThan(top('r1')));
      expect(top('r1'), lessThan(top('c2')));
      // 답글은 댓글보다 들여 그린다.
      double left(String id) => tester.getTopLeft(find.text('댓글 $id')).dx;
      expect(left('r1'), greaterThan(left('c1')));
      expect(left('c2'), left('c1'));
    });

    // 전에는 제목 없는 가짜 글로 그려, 공감·스크랩·댓글칸이 살아 있었다(5차).
    // 손님 눈 목록 28 '포2': 끊긴 채로 열면 댓글이 있는 글도 '댓글 0'이었고,
    // 처음 여는 글은 지워졌다고 했다.
    testWidgets('댓글을 못 불러왔으면 없다고 하지 않고, 다시 부를 수 있다', (tester) async {
      repo
        ..commentsFailure = Exception('unavailable')
        ..comments = [];
      await open(tester);
      expect(find.text('댓글 0'), findsNothing);
      expect(find.text(loadFailedMessage), findsOneWidget);

      repo.commentsFailure = null;
      await tester.ensureVisible(find.text('다시 불러오기'));
      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text(loadFailedMessage), findsNothing);
      expect(find.text('댓글 0'), findsOneWidget);
    });

    // 전에는 '첫 댓글을 남겨 보세요'와 '댓글 쓰기' 단추가 있었다. 위 '댓글 0'과
    // 아래 입력칸이 같은 말을 하고, 단추는 그 입력칸을 눌러 줄 뿐이었다(12-28).
    testWidgets('댓글이 없으면 개수와 입력칸만 있다', (tester) async {
      repo.comments = [];
      await open(tester);
      expect(find.text('댓글 0'), findsOneWidget);
      expect(find.textContaining('첫 댓글'), findsNothing);
      expect(find.text('댓글 쓰기'), findsNothing);
      expect(inputHint(tester), '댓글을 남겨 보세요');
    });

    testWidgets('끊겨서 못 연 글은 지워졌다고 하지 않고, 다시 부르면 열린다', (tester) async {
      repo.postFailure = Exception('unavailable');
      await open(tester);
      expect(find.text(missingPostDescription), findsNothing);
      expect(find.text(loadFailedMessage), findsOneWidget);

      repo.postFailure = null;
      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.byType(MissingPostView), findsNothing);
    });

    testWidgets('없는 글이면 글처럼 그리지 않고 댓글칸도 없다', (tester) async {
      repo.post = null;
      await open(tester);

      expect(find.byType(MissingPostView), findsOneWidget);
      expect(find.byType(BoardCommentInputBar), findsNothing);
      expect(find.textContaining('공감'), findsNothing);
    });
  });

  group('댓글 보내기', () {
    testWidgets('빈 채로 누르면 보내지 않고 까닭을 말한다', (tester) async {
      await open(tester);
      await send(tester, '   ');

      expect(repo.added, isEmpty);
      expect(find.text(commentBlockedReason(hasText: false, replying: false)!),
          findsOneWidget);
    });

    // 키보드의 보내기는 단추를 거치지 않고 곧장 보내는 길로 간다.
    testWidgets('키보드의 보내기로도 보내고, 빈 채면 보내지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(repo.added, isEmpty);
      // 올리려다 실패한 것이 아니다 - 아예 나서지 않는다(실패 알림도 없다).
      expect(find.byType(SnackBar), findsNothing);

      await tester.enterText(find.byType(TextField), '키보드로 보내요');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(repo.added.single.$2.content, '키보드로 보내요');
    });

    testWidgets('이 글에, 빈칸을 걷고, 내 이름으로 보내고 칸을 비운다', (tester) async {
      await open(tester);
      await send(tester, '  저도 해 볼게요 ');

      expect(repo.added, hasLength(1));
      final (postId, comment) = repo.added.single;
      expect(postId, 'p1');
      expect(comment.content, '저도 해 볼게요');
      expect(comment.authorId, 'me');
      expect(comment.authorNickname, '앵무');
      expect(comment.authorAvatarUrl, 'https://example.com/me.png');
      expect(comment.parentId, isNull);
      expect(comment.postType, 'board');

      expect(inputText(tester), isEmpty);
      expect(find.text('저도 해 볼게요'), findsOneWidget);
      expect(find.text('댓글 2'), findsOneWidget);
    });

    // 안드로이드 점검 139: 댓글을 적다 뒤로를 누르면 묻지 않고 나가 적은 글이
    // 사라졌다. 글쓰기 화면처럼 묻는다. 보내서 칸이 비면 묻지 않는다.
    testWidgets('댓글을 적은 채 뒤로를 누르면 버릴지 묻고, 보낸 뒤에는 묻지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '적다 마는 댓글');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-keep')));
      await settle(tester);
      expect(inputText(tester), '적다 마는 댓글');

      await tester.tap(find.byKey(const ValueKey('comment-send')));
      await settle(tester);
      expect(inputText(tester), isEmpty);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    });

    testWidgets('이름이 없는 사람은 알 수 없음으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await send(tester, '저도요');

      expect(repo.added.single.$2.authorNickname, commentUnknownNickname);
      expect(repo.added.single.$2.authorAvatarUrl, isNull);
    });

    testWidgets('로그인하지 않았으면 보내지 않고 알리며 쓴 글은 그대로 둔다', (tester) async {
      user.user = null;
      await open(tester);
      await send(tester, '저도요');

      expect(repo.added, isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(inputText(tester), '저도요');
    });

    // 미리 비우는 것은 빨라 보이려는 것이지 다시 치라는 뜻이 아니다.
    testWidgets('못 올렸으면 쓴 글을 돌려주고 알린다(원문 감춤)', (tester) async {
      repo.failure = Exception('INTERNAL boom');
      await open(tester);
      await send(tester, '  저도 해 볼게요 ');

      expect(repo.added, hasLength(1));
      expect(inputText(tester), '저도 해 볼게요');
      expect(find.text(communityErrorText(CommunityJob.write, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
      expect(find.text('댓글 1'), findsOneWidget);
    });
  });

  group('답글', () {
    Future<void> tapReply(WidgetTester tester) async {
      await tester.tap(find.text(CommentReplyButton.label));
      await settle(tester);
    }

    testWidgets('답글을 누르면 누구에게 다는지 보이고 말이 답글로 바뀐다', (tester) async {
      await open(tester);
      await tapReply(tester);

      expect(find.text(replyingToLabel('지나가는새')), findsOneWidget);
      expect(inputHint(tester), commentInputHint(replying: true));
      expect(
          find.byTooltip(commentSendTooltip(replying: true)), findsOneWidget);

      // 빈 채로 누르면 '답글'이라고 말한다.
      await tester.tap(find.byKey(const ValueKey('comment-send')));
      await settle(tester);
      expect(find.text(commentBlockedReason(hasText: false, replying: true)!),
          findsOneWidget);
    });

    // 가로로 눕힌 작은 폰(12-25). 머리줄·답글 줄·적는 칸이 자판 위 자리를 넘쳐
    // 적는 칸이 자판 뒤로 밀렸다.
    testWidgets('가로에서 자판을 올려도 답글 칸이 자판 위에 있다', (tester) async {
      await open(tester);
      community.setReplyingTo('p1', _comment('c1'));
      tester.view.physicalSize = const Size(640, 360);
      tester.view.padding = const FakeViewPadding(top: 24);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(BoardCommentInputBar)).bottom,
          lessThanOrEqualTo(160));
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
    });

    testWidgets('보내면 그 댓글의 답글로 올라가고 답글 상태가 풀린다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await send(tester, '맞아요');

      final (postId, comment) = repo.added.single;
      expect(postId, 'p1');
      expect(comment.parentId, 'c1');
      expect(comment.content, '맞아요');
      expect(find.text(replyingToLabel('지나가는새')), findsNothing);
      expect(inputHint(tester), commentInputHint(replying: false));
    });

    testWidgets('닫기를 누르면 댓글로 돌아가 답글이 아닌 댓글로 올라간다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await tester.tap(find.descendant(
          of: find.byType(BoardCommentInputBar),
          matching: find.byIcon(Icons.close)));
      await settle(tester);
      expect(find.text(replyingToLabel('지나가는새')), findsNothing);

      await send(tester, '그냥 댓글');
      expect(repo.added.single.$2.parentId, isNull);
    });

    testWidgets('답글을 못 올렸으면 쓴 글을 돌려주고 답글 상태가 그대로 남는다', (tester) async {
      repo.failure = Exception('INTERNAL boom');
      await open(tester);
      await tapReply(tester);
      await send(tester, '맞아요');

      expect(repo.added.single.$2.parentId, 'c1');
      expect(inputText(tester), '맞아요');
      // 다시 누르면 여전히 그 댓글의 답글로 간다.
      expect(find.text(replyingToLabel('지나가는새')), findsOneWidget);
      repo.failure = null;
      await tester.tap(find.byKey(const ValueKey('comment-send')));
      await settle(tester);
      expect(repo.added, hasLength(2));
      expect(repo.added.last.$2.parentId, 'c1');
    });
  });

  group('공감·스크랩', () {
    testWidgets('누르면 이 글에 내 이름으로 켜고 수가 오른다', (tester) async {
      await open(tester);
      await tester.tap(find.text('공감 3'));
      await settle(tester);

      expect(repo.calls, contains('like p1 me true'));
      expect(find.text('공감 4'), findsOneWidget);

      await tester.tap(find.text('스크랩'));
      await settle(tester);
      expect(repo.calls, contains('scrap p1 me true'));
    });

    testWidgets('다시 누르면 끈다', (tester) async {
      await open(tester);
      await tester.tap(find.text('공감 3'));
      await settle(tester);
      await tester.tap(find.text('공감 4'));
      await settle(tester);

      expect(repo.calls.where((c) => c.startsWith('like')),
          ['like p1 me true', 'like p1 me false']);
      expect(find.text('공감 3'), findsOneWidget);
    });

    testWidgets('로그인하지 않았으면 알리고 서버에 가지 않는다', (tester) async {
      user.user = null;
      await open(tester);
      await tester.tap(find.text('공감 3'));
      await settle(tester);

      expect(repo.calls.where((c) => c.startsWith('like')), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(find.text('공감 3'), findsOneWidget);
    });
  });

  group('댓글 좋아요', () {
    testWidgets('누르면 이 글의 그 댓글에 내 이름으로 켠다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('좋아요'));
      await settle(tester);

      expect(repo.calls, contains('comment-like p1 c1 me true'));
    });

    // 전에는 말없이 돌아섰다(반복 360에서 찾음, 2026-12-03 고침). 질문 화면의
    // 답변 좋아요처럼 로그인하라고 알린다.
    testWidgets('로그인하지 않았으면 좋아요를 안 하고 로그인하라고 알린다', (tester) async {
      user.user = null;
      await open(tester);
      await tester.tap(find.byTooltip('좋아요'));
      await settle(tester);

      expect(repo.calls.where((c) => c.startsWith('comment-like')), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });
  });

  group('옵션', () {
    testWidgets('글 옵션과 댓글 옵션이 열린다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('글 옵션'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      // 남의 글이라 신고가 있다.
      expect(find.text('신고'), findsOneWidget);
      await tester.tapAt(const Offset(220, 40));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('댓글 옵션'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('신고'), findsOneWidget);
    });
  });

  testWidgets('뒤로를 누르면 닫힌다', (tester) async {
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const BoardViewScreen(postId: 'p1'))),
              child: const Text('게시판 목록'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('게시판 목록'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(BoardViewScreen), findsOneWidget);

    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.byType(BoardViewScreen), findsNothing);
  });
}
