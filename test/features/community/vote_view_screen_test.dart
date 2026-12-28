// 투표 보기 화면에서 투표하고 댓글을 보내면(정리 잡 반복 362).
//
// **투표는 한 번 하면 바꿀 수 없다.** Provider 쪽(되돌리기·수 올리기)은 묶여 있지만
// 이 화면(278줄)은 한 줄도 돌지 않았다. 화면이 잘못 이으면
// - 고른 것과 다른 항목에 표가 간다
// - 취소했는데 투표된다
// - 못 했는데 한 것처럼 결과가 남는다
//
// 실행: flutter test test/features/community/vote_view_screen_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_reply_button.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_row.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/domain/community_deadline.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/vote/presentation/vote_confirm_text.dart';
import 'package:parrokit/features/community/vote/presentation/vote_view_screen.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me', displayName: '앵무');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버로 가는 부름을 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  Post? post = _vote();
  List<Comment> comments = [];

  /// 내가 이미 한 투표(글 id → 고른 항목).
  Map<String, int> myVotes = {};

  final calls = <String>[];
  final added = <(String, Comment)>[];

  /// 다음 쓰기가 던질 것. null이면 된다.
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
    final error = postFailure;
    if (error != null) throw error;
    return post;
  }

  Object? postFailure;

  @override
  Future<List<Comment>> getComments(String postId) async {
    final error = commentsFailure;
    if (error != null) throw error;
    return comments;
  }

  Object? commentsFailure;

  @override
  Future<Set<String>> getLikedCommentIds(String userId) async => {};

  @override
  Future<Map<String, bool>> getUserPostActions(
          String postId, String userId) async =>
      {'isLiked': false, 'isScrapped': false};

  @override
  Future<Map<String, int>> getMyVotes(
      String userId, List<String> postIds) async {
    calls.add('my-votes $userId ${postIds.join(',')}');
    return Map.of(myVotes);
  }

  @override
  Future<void> incrementViewCount(String postId) async =>
      calls.add('view $postId');

  @override
  Future<void> votePost(String postId, String userId, int optionIndex) async {
    calls.add('vote $postId $userId $optionIndex');
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<void> toggleLike(String postId, String userId, bool isLiked) async =>
      calls.add('like $postId $userId $isLiked');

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

Post _vote() => Post(
      id: 'v1',
      postType: 'vote',
      category: '투표',
      title: '뭐가 더 좋아요',
      content: '쉐도잉 하기에',
      snippet: '쉐도잉 하기에',
      authorId: 'writer',
      authorNickname: '글쓴이',
      likeCount: 4,
      voteOptions: const [
        VoteOption(id: '0', text: '미드', count: 2),
        VoteOption(id: '1', text: '영드', count: 1),
      ],
      voteEndTime: DateTime.now().add(const Duration(days: 2)),
    );

Comment _comment(String id, {String? parent}) => Comment(
      id: id,
      authorId: 'other',
      authorNickname: '지나가는새',
      content: '댓글 $id',
      postId: 'v1',
      postType: 'vote',
      parentId: parent,
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = _User();
    repo = _Repo()..comments = [_comment('c1')];
    community = CommunityProvider(
      repository: repo,
      imageService: _Images(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 투표 목록에서 눌러 들어온 꼴. 다 읽을 때까지 넘긴다.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1500);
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
        home: const VoteViewScreen(voteId: 'v1'),
      ),
    ));
    // 조회수는 SharedPreferences를 거쳐 진짜 비동기로 끝난다.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          (repo.post == null || repo.calls.any((c) => c.startsWith('view')))) {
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

  Finder sendButton({bool replying = false}) =>
      find.byTooltip(commentSendTooltip(replying: replying));

  Future<void> send(WidgetTester tester, String text,
      {bool replying = false}) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(sendButton(replying: replying));
    await settle(tester);
  }

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  String? inputHint(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText;

  /// 항목을 눌러 확인 창을 띄운다.
  Future<void> pick(WidgetTester tester, String option) async {
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
    expect(find.text(voteConfirmMessage(option)), findsOneWidget);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, '투표하기'));
    await tester.pumpAndSettle();
  }

  Iterable<String> votes() => repo.calls.where((c) => c.startsWith('vote '));

  group('열면', () {
    testWidgets('투표와 댓글을 보여 주고 조회수를 한 번 올린다', (tester) async {
      await open(tester);

      expect(find.text('투표'), findsOneWidget);
      expect(find.text('뭐가 더 좋아요'), findsOneWidget);
      expect(find.text('미드'), findsOneWidget);
      expect(find.text('영드'), findsOneWidget);
      expect(find.text('3명 참여'), findsOneWidget);
      expect(find.text('댓글 1'), findsOneWidget);
      expect(find.text('댓글 c1'), findsOneWidget);
      expect(inputHint(tester), commentInputHint(replying: false));
      // 아직 안 했으니 결과(%)는 안 보인다.
      expect(find.textContaining('%'), findsNothing);
      expect(repo.calls.where((c) => c == 'view v1'), hasLength(1));
      expect(repo.calls, contains('my-votes me v1'));
    });

    // 전에는 이름을 줄이지 않아 시간과 '댓글 옵션'이 화면 밖으로 밀렸다
    // (손님 눈 목록 31 '느2').
    testWidgets('이름이 아주 긴 사람의 댓글도 시간·메뉴가 화면 안에 있다', (tester) async {
      const name = 'Christopher Alexander Montgomery-Worthington III';
      user.user = const AppUser(id: 'me', displayName: name);
      repo.comments = [_comment('c1').copyWith(authorId: 'me')];
      await open(tester);

      expect(tester.takeException(), isNull);
      expect(find.text(name), findsOneWidget);
      expect(tester.getRect(find.byTooltip('댓글 옵션')).right,
          lessThanOrEqualTo(440));
    });

    // 그 밑의 '첫 댓글을 남겨 보세요.'는 뺐다. 아래 입력칸이 같은 말을
    // 한다(12-28).
    testWidgets('댓글이 없으면 0개라고만 한다', (tester) async {
      repo.comments = [];
      await open(tester);
      expect(find.text('댓글 0'), findsOneWidget);
      expect(find.textContaining('첫 댓글'), findsNothing);
    });

    // 손님 눈 목록 28 '포2': 터널에서 열면 댓글이 여섯 개인 글도 '댓글 0'이었다.
    testWidgets('댓글을 못 불러왔으면 0개라고 하지 않고, 다시 부를 수 있다', (tester) async {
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

    testWidgets('끊겨서 못 연 글은 지워졌다고 하지 않고, 다시 부르면 열린다', (tester) async {
      repo.postFailure = Exception('unavailable');
      await open(tester);
      expect(find.text(missingPostDescription), findsNothing);
      expect(find.text(loadFailedMessage), findsOneWidget);

      repo.postFailure = null;
      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.byType(MissingPostView), findsNothing);
      expect(repo.calls, contains('my-votes me v1'));
    });

    testWidgets('없는 투표면 글처럼 그리지 않고 입력 줄도 없다', (tester) async {
      repo.post = null;
      await open(tester);

      expect(find.byType(MissingPostView), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('마감된 투표는 참여하지 않았어도 결과로 열린다', (tester) async {
      repo.post = _vote().copyWith(
          voteEndTime: DateTime.now().subtract(const Duration(hours: 1)));
      await open(tester);
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('마감 지남'), findsOneWidget);
      await tester.tap(find.text('미드'));
      await settle(tester);
      expect(find.text(voteConfirmTitle), findsNothing);
    });

    // 이름을 72칸에 넣어 'Listenin/g to pod/casts'로 끊기고, 큰 글씨에서는
    // '67'과 '%'가 두 줄로 갈라졌다(손님 눈 목록 41 '더3', 12-27).
    testWidgets('큰 글씨와 긴 항목에서도 이름과 %가 끊기지 않는다', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const long = 'Listening to podcasts every morning';
      repo.post = _vote().copyWith(voteOptions: const [
        VoteOption(id: '0', text: long, count: 5),
        VoteOption(id: '1', text: '영드', count: 0),
      ], voteEndTime: DateTime.now().subtract(const Duration(hours: 1)));
      await open(tester);
      final oneLine = tester.getSize(find.text('0%')).height;
      expect(tester.getSize(find.text('100%')).height, oneLine);
      // 막대 옆 72칸이 아니라 카드 너비를 쓴다.
      expect(tester.getSize(find.text(long)).width, greaterThan(200));
    });

    testWidgets('고르는 칸도 긴 항목이 잘리지 않게 커진다', (tester) async {
      const long = '자막 없이 영화 한 편을 처음부터 끝까지 보고 나서 줄거리를 말해 보는 것, 그리고 다시 보는 것';
      repo.post = _vote().copyWith(voteOptions: const [
        VoteOption(id: '0', text: long, count: 0),
        VoteOption(id: '1', text: '영드', count: 0),
      ]);
      await open(tester);
      final box = find
          .ancestor(of: find.text(long), matching: find.byType(Container))
          .first;
      expect(tester.getSize(box).height,
          greaterThanOrEqualTo(tester.getSize(find.text(long)).height + 24));
      expect(tester.getSize(find.text(long)).height, greaterThan(28));
    });

    // 서버는 마감을 보지 않는다. 앱이 막지 않으면 끝난 뒤에도 표가 들어간다.
    testWidgets('글을 펴 둔 사이 마감이 지났으면 표를 보내지 않고 알린다', (tester) async {
      addTearDown(() => newDayClock = DateTime.now);
      await open(tester);
      await tester.tap(find.text('미드'));
      await settle(tester);
      expect(find.text(voteConfirmMessage('미드')), findsOneWidget);

      newDayClock = () => DateTime.now().add(const Duration(days: 3));
      await tester.tap(find.widgetWithText(TextButton, '투표하기'));
      await settle(tester);
      expect(repo.calls.where((c) => c.startsWith('vote ')), isEmpty);
      expect(find.text(voteClosedText), findsOneWidget);
      // 그 자리에서 결과로 바뀐다.
      expect(find.text('67%'), findsOneWidget);
    });

    testWidgets('이미 한 투표는 결과로 열리고 다시 고를 수 없다', (tester) async {
      repo.myVotes = {'v1': 1};
      await open(tester);

      // 2표 : 1표
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      await tester.tap(find.text('미드'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(votes(), isEmpty);
    });

    testWidgets('로그인하지 않았으면 내 투표를 읽으러 가지 않는다', (tester) async {
      user.user = null;
      await open(tester);

      expect(repo.calls.where((c) => c.startsWith('my-votes')), isEmpty);
      expect(find.text('미드'), findsOneWidget);
    });
  });

  group('투표하기', () {
    testWidgets('항목을 누르면 바꿀 수 없다고 묻기만 하고 아직 투표하지 않는다', (tester) async {
      await open(tester);
      await pick(tester, '미드');

      // 제목과 단추가 같은 말('투표하기')이다.
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(voteConfirmTitle), findsNWidgets(2));
      expect(votes(), isEmpty);
    });

    testWidgets('취소하면 투표하지 않는다', (tester) async {
      await open(tester);
      await pick(tester, '미드');
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();

      expect(votes(), isEmpty);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('투표하면 고른 그 항목에 내 이름으로 가고 결과가 보인다', (tester) async {
      await open(tester);
      await pick(tester, '영드');
      await confirm(tester);

      expect(votes(), ['vote v1 me 1']);
      // 2 : 2가 됐다.
      expect(find.text('50%'), findsNWidgets(2));
      expect(find.text('4명 참여'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('첫 항목을 고르면 첫 항목으로 간다', (tester) async {
      await open(tester);
      await pick(tester, '미드');
      await confirm(tester);

      expect(votes(), ['vote v1 me 0']);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
    });

    testWidgets('로그인하지 않았으면 알리고 투표하지 않는다', (tester) async {
      user.user = null;
      await open(tester);
      await pick(tester, '미드');
      await confirm(tester);

      expect(votes(), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });

    // 전에는 고른 것이 말없이 되돌아갔다(5차 381).
    testWidgets('못 했으면 까닭을 알리고(원문 감춤) 고르기 전으로 돌아가 다시 할 수 있다', (tester) async {
      repo.failure = Exception('INTERNAL votePost');
      await open(tester);
      await pick(tester, '미드');
      await confirm(tester);

      expect(votes(), hasLength(1));
      expect(find.text(communityErrorText(CommunityJob.vote, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('3명 참여'), findsOneWidget);

      repo.failure = null;
      await pick(tester, '미드');
      await confirm(tester);
      expect(votes(), hasLength(2));
      expect(find.text('75%'), findsOneWidget);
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

    testWidgets('이 투표에, 빈칸을 걷고, 내 이름으로 보내고 칸을 비운다', (tester) async {
      await open(tester);
      await send(tester, '  저는 미드요 ');

      final (postId, comment) = repo.added.single;
      expect(postId, 'v1');
      expect(comment.content, '저는 미드요');
      expect(comment.authorId, 'me');
      expect(comment.authorNickname, '앵무');
      expect(comment.parentId, isNull);
      expect(comment.postType, 'vote');
      expect(inputText(tester), isEmpty);
      expect(find.text('저는 미드요'), findsOneWidget);
      expect(find.text('댓글 2'), findsOneWidget);
    });

    // 전에는 투표 화면만 빈 이름으로 올렸다(5차 398).
    testWidgets('이름이 없는 사람은 알 수 없음으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await send(tester, '저도요');
      expect(repo.added.single.$2.authorNickname, commentUnknownNickname);
    });

    testWidgets('키보드의 보내기로도 보내고, 빈 채면 나서지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(repo.added, isEmpty);
      expect(find.byType(SnackBar), findsNothing);

      await tester.enterText(find.byType(TextField), '키보드로 보내요');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(repo.added.single.$2.content, '키보드로 보내요');
    });

    testWidgets('로그인하지 않았으면 보내지 않고 알리며 쓴 글은 그대로 둔다', (tester) async {
      user.user = null;
      await open(tester);
      await send(tester, '저도요');

      expect(repo.added, isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(inputText(tester), '저도요');
    });

    testWidgets('못 올렸으면 쓴 글을 돌려주고 알린다(원문 감춤)', (tester) async {
      repo.failure = Exception('INTERNAL boom');
      await open(tester);
      await send(tester, '  저는 미드요 ');

      expect(inputText(tester), '저는 미드요');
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

    testWidgets('답글 쓰기를 누르면 누구에게 다는지 보이고 말이 답글로 바뀐다', (tester) async {
      await open(tester);
      await tapReply(tester);

      expect(find.text(replyingToLabel('지나가는새')), findsOneWidget);
      expect(inputHint(tester), commentInputHint(replying: true));
      expect(sendButton(replying: true), findsOneWidget);

      // 빈 채로 누르면 '답글'이라고 말한다.
      await tester.tap(sendButton(replying: true));
      await settle(tester);
      expect(find.text(commentBlockedReason(hasText: false, replying: true)!),
          findsOneWidget);
    });

    testWidgets('보내면 그 댓글의 답글로 올라가고 답글 상태가 풀린다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await send(tester, '맞아요', replying: true);

      final (postId, comment) = repo.added.single;
      expect(postId, 'v1');
      expect(comment.parentId, 'c1');
      expect(find.text(replyingToLabel('지나가는새')), findsNothing);
      expect(inputHint(tester), commentInputHint(replying: false));
    });

    testWidgets('닫기를 누르면 댓글로 돌아간다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      expect(find.text(replyingToLabel('지나가는새')), findsNothing);

      await send(tester, '그냥 댓글');
      expect(repo.added.single.$2.parentId, isNull);
    });

    testWidgets('답글은 제 댓글 바로 아래에 놓인다', (tester) async {
      repo.comments = [
        _comment('c1'),
        _comment('c2'),
        _comment('r1', parent: 'c1'),
      ];
      await open(tester);

      expect(find.text('댓글 3'), findsOneWidget);
      double top(String id) => tester.getTopLeft(find.text('댓글 $id')).dy;
      expect(top('c1'), lessThan(top('r1')));
      expect(top('r1'), lessThan(top('c2')));
      // 답글은 댓글보다 들여 그린다.
      double left(String id) => tester.getTopLeft(find.text('댓글 $id')).dx;
      expect(left('r1'), greaterThan(left('c1')));
      expect(left('c2'), left('c1'));
    });
  });

  group('공감과 댓글 좋아요', () {
    Finder commentHeart() => find.descendant(
        of: find.byType(CommentRow),
        matching: find.byIcon(Icons.favorite_border_rounded));

    testWidgets('투표 공감을 누르면 이 투표에 내 이름으로 켠다', (tester) async {
      await open(tester);
      expect(find.text('공감 4'), findsOneWidget);
      // 누르는 곳은 글자가 아니라 엄지 그림이다.
      await tester.tap(find.byIcon(Icons.thumb_up_outlined));
      await settle(tester);
      expect(repo.calls, contains('like v1 me true'));
      expect(find.text('공감 5'), findsOneWidget);
    });

    testWidgets('댓글 좋아요를 누르면 이 투표의 그 댓글에 내 이름으로 켠다', (tester) async {
      await open(tester);
      await tester.tap(commentHeart());
      await settle(tester);
      expect(repo.calls, contains('comment-like v1 c1 me true'));
    });

    // 전에는 말없이 돌아섰다(반복 360에서 찾음, 2026-12-03 고침).
    testWidgets('로그인하지 않고 댓글 좋아요를 누르면 안 하고 로그인하라고 알린다', (tester) async {
      user.user = null;
      await open(tester);
      await tester.tap(commentHeart());
      await settle(tester);

      expect(repo.calls.where((c) => c.startsWith('comment-like')), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });
  });
}
