// 질문 보기 화면에서 답변을 채택하고, 답변·답글을 보내면(정리 잡 반복 361).
//
// 채택은 **크래커가 넘어가는** 일이고 되돌릴 수 없다. Provider와 서버 쪽은 묶여 있지만
// 이 화면(427줄)은 한 줄도 돌지 않았다. 화면이 잘못 이으면
// - 남의 질문에, 이미 채택한 질문에, 내 답변에 '채택하기'가 뜬다
// - 취소했는데 채택된다
// - 다른 답변이, 다른 액수로 채택된다
//
// 사진이 있는 사람·답변은 다루지 않는다(화면이 NetworkImage로 곧장 받는다).
//
// 실행: flutter test test/features/community/question/question_view_screen_test.dart
import 'dart:async';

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
import 'package:parrokit/features/community/question/presentation/question_view_screen.dart';
import 'package:parrokit/features/community/question/presentation/question_words.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_reply_button.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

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

  Post? post = _question();
  List<Comment> comments = [];

  final calls = <String>[];
  final added = <(String, Comment)>[];
  final accepted = <String>[];

  /// 다음 쓰기가 던질 것. null이면 된다.
  Object? failure;

  /// 채워 두면 채택이 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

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
  Object? commentsFailure;

  @override
  Future<List<Comment>> getComments(String postId) async {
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

  @override
  Future<void> acceptAnswer({
    required String postId,
    required String commentId,
    required String answererId,
    required int rewardCrackers,
  }) async {
    accepted.add('$postId $commentId $answererId $rewardCrackers');
    await gate?.future;
    final error = failure;
    if (error != null) throw error;
  }
}

class _Images extends CommunityImageService {
  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async {}
}

Post _question({String author = 'me', String status = 'waiting'}) => Post(
      id: 'q1',
      postType: 'question',
      category: 'Q&A',
      title: '이 표현 맞나요',
      content: '문맥이 궁금해요',
      snippet: '문맥이 궁금해요',
      authorId: author,
      authorNickname: author == 'me' ? '앵무' : '질문한새',
      rewardCrackers: 300,
      questionStatus: status,
      likeCount: 1,
    );

Comment _answer(String id, {String author = 'other', String? parent}) =>
    Comment(
      id: id,
      authorId: author,
      authorNickname: author == 'me' ? '앵무' : '답하는새',
      content: '답변 $id',
      postId: 'q1',
      postType: 'question',
      parentId: parent,
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = _User();
    repo = _Repo()..comments = [_answer('a1')];
    community = CommunityProvider(
      repository: repo,
      imageService: _Images(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 질문 목록에서 눌러 들어온 꼴. 다 읽을 때까지 넘긴다.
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
        home: const QuestionViewScreen(questionId: 'q1'),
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

  /// 아래 입력 줄의 보내기 단추('답글').
  Finder sendButton() => find.widgetWithText(TextButton, '답글');

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(sendButton());
    await settle(tester);
  }

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  String? inputHint(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText;

  Finder acceptButton() => find.text('채택하기');

  /// 채택을 눌러 확인 창을 띄운다.
  Future<void> askAccept(WidgetTester tester) async {
    await tester.tap(acceptButton());
    await tester.pumpAndSettle();
    expect(find.text(questionAcceptTitle), findsOneWidget);
  }

  group('열면', () {
    testWidgets('질문과 답변을 보여 주고 조회수를 한 번 올린다', (tester) async {
      await open(tester);

      expect(find.text('이 표현 맞나요'), findsOneWidget);
      expect(find.text('문맥이 궁금해요'), findsOneWidget);
      expect(find.text('답변 a1'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('question-detail-reward')), findsOneWidget);
      expect(inputHint(tester), questionInputHint(replying: false));
      expect(repo.calls.where((c) => c == 'view q1'), hasLength(1));
    });

    testWidgets('이름이 아주 긴 사람의 질문도 보상 표시가 화면 안에 있다', (tester) async {
      const name = 'Christopher Alexander Montgomery-Worthington III';
      user.user = const AppUser(id: 'me', displayName: name);
      await open(tester);

      expect(tester.takeException(), isNull);
      expect(find.text(name), findsOneWidget);
      expect(
          tester
              .getRect(find.byKey(const ValueKey('question-detail-reward')))
              .right,
          lessThanOrEqualTo(440));
    });

    // 그 밑의 '아직 답변이 없어요. 첫 답변을 남겨 주세요.'는 뺐다. 위 개수와
    // 아래 입력칸이 같은 말을 한다(12-28).
    testWidgets('답변이 없으면 0개라고만 한다', (tester) async {
      repo.comments = [];
      await open(tester);
      expect(find.text(questionAnswerCountLabel(0)), findsOneWidget);
      expect(find.textContaining('첫 답변'), findsNothing);
      expect(find.textContaining('아직 답변이 없어요'), findsNothing);
    });

    testWidgets('채택된 답변이 맨 위로 오고 답글은 제 답변을 따라간다', (tester) async {
      repo.post = _question(status: 'resolved');
      repo.comments = [
        _answer('a1'),
        _answer('a2').copyWith(isAccepted: true),
        _answer('r1', parent: 'a1'),
        _answer('r2', parent: 'a2'),
      ];
      await open(tester);

      double top(String id) => tester.getTopLeft(find.text('답변 $id')).dy;
      // 서버 차례는 a1, a2, r1, r2지만 채택된 a2가 위로 간다.
      expect(top('a2'), lessThan(top('r2')));
      expect(top('r2'), lessThan(top('a1')));
      expect(top('a1'), lessThan(top('r1')));
      expect(find.text('채택된 답변'), findsOneWidget);
    });

    testWidgets('채택된 답변이 없으면 받은 차례 그대로다', (tester) async {
      repo.comments = [
        _answer('a1'),
        _answer('a2'),
        _answer('r1', parent: 'a1')
      ];
      await open(tester);

      double top(String id) => tester.getTopLeft(find.text('답변 $id')).dy;
      expect(top('a1'), lessThan(top('r1')));
      expect(top('r1'), lessThan(top('a2')));
      // 답글은 답변보다 들여 그린다.
      double left(String id) => tester.getTopLeft(find.text('답변 $id')).dx;
      expect(left('r1'), greaterThan(left('a1')));
      expect(left('a2'), left('a1'));
    });

    // 손님 눈 목록 28 '포2': 끊긴 채로 열면 댓글이 있는 글도 '댓글 0'이었고,
    // 처음 여는 글은 지워졌다고 했다.
    testWidgets('댓글을 못 불러왔으면 없다고 하지 않고, 다시 부를 수 있다', (tester) async {
      repo
        ..commentsFailure = Exception('unavailable')
        ..comments = [];
      await open(tester);
      expect(find.text(loadFailedMessage), findsOneWidget);

      repo.commentsFailure = null;
      await tester.ensureVisible(find.text('다시 불러오기'));
      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text(loadFailedMessage), findsNothing);
      expect(find.text(questionAnswerCountLabel(0)), findsOneWidget);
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

    testWidgets('없는 질문이면 글처럼 그리지 않고 입력 줄도 없다', (tester) async {
      repo.post = null;
      await open(tester);

      expect(find.byType(MissingPostView), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(acceptButton(), findsNothing);
    });
  });

  group('채택하기가 보이는 때', () {
    testWidgets('내 질문이 답을 기다리는 중이고 남의 답변일 때만', (tester) async {
      repo.comments = [
        _answer('a1'),
        _answer('mine', author: 'me'),
        _answer('r1', parent: 'a1'),
      ];
      await open(tester);

      // 남의 답변 하나에만 뜬다. 내 답변과 답글에는 없다.
      expect(acceptButton(), findsOneWidget);
    });

    testWidgets('남의 질문에는 없다', (tester) async {
      repo.post = _question(author: 'someone');
      await open(tester);
      expect(acceptButton(), findsNothing);
    });

    testWidgets('이미 채택한 질문에는 없다', (tester) async {
      repo.post = _question(status: 'resolved');
      await open(tester);
      expect(acceptButton(), findsNothing);
    });

    testWidgets('마감이 지난 질문에는 없다', (tester) async {
      repo.post = _question(status: 'expired');
      await open(tester);
      expect(acceptButton(), findsNothing);
    });

    testWidgets('로그인하지 않았으면 없다', (tester) async {
      user.user = null;
      await open(tester);
      expect(acceptButton(), findsNothing);
    });
  });

  group('채택', () {
    testWidgets('누르면 얼마를 보내는지 묻기만 하고 아직 채택하지 않는다', (tester) async {
      await open(tester);
      await askAccept(tester);

      expect(find.text(questionAcceptMessage(300)), findsOneWidget);
      expect(repo.accepted, isEmpty);
    });

    testWidgets('취소하면 채택하지 않는다', (tester) async {
      await open(tester);
      await askAccept(tester);
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();

      expect(repo.accepted, isEmpty);
      expect(acceptButton(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('창 밖을 눌러 닫아도 채택하지 않는다', (tester) async {
      await open(tester);
      await askAccept(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text(questionAcceptTitle), findsNothing);
      expect(repo.accepted, isEmpty);
    });

    testWidgets('채택하면 그 답변을, 그 사람에게, 건 크래커만큼 보내고 알린다', (tester) async {
      repo.comments = [_answer('a0', author: 'me'), _answer('a1')];
      await open(tester);
      await askAccept(tester);
      await tester.tap(find.widgetWithText(TextButton, '채택하기'));
      await settle(tester);

      expect(repo.accepted, ['q1 a1 other 300']);
      expect(find.text('답변을 채택했어요! 🍪'), findsOneWidget);
      // 채택된 질문이 됐으니 더는 채택할 수 없다.
      expect(acceptButton(), findsNothing);
      expect(find.text('채택된 답변'), findsOneWidget);
    });

    testWidgets('채택하는 동안에는 화면을 덮어 다른 것을 못 누른다', (tester) async {
      repo.gate = Completer<void>();
      await open(tester);
      await askAccept(tester);
      await tester.tap(find.widgetWithText(TextButton, '채택하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // 덮개에 막혀 한 번 더 눌리지 않는다.
      await tester.tap(acceptButton(), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(questionAcceptTitle), findsNothing);
      expect(repo.accepted, hasLength(1));

      repo.gate!.complete();
      await settle(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('답변을 채택했어요! 🍪'), findsOneWidget);
    });

    testWidgets('못 했으면 채택했다고 하지 않고 까닭을 알리며(원문 감춤) 다시 할 수 있다', (tester) async {
      repo.failure = Exception('INTERNAL acceptAnswer');
      await open(tester);
      await askAccept(tester);
      await tester.tap(find.widgetWithText(TextButton, '채택하기'));
      await settle(tester);

      expect(find.text('답변을 채택했어요! 🍪'), findsNothing);
      expect(find.text(communityErrorText(CommunityJob.accept, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(acceptButton(), findsOneWidget);
      expect(find.text('채택된 답변'), findsNothing);
    });
  });

  group('답변 보내기', () {
    // 지금 동작: 게시판은 까닭('댓글을 적어야…')을 말하는데 여기는 말이 없다.
    // 전에는 말없이 아무 일도 없었다(2026-12-04, 사용자 요청으로 알린다).
    testWidgets('빈 채로 누르면 보내지 않고 답변을 적으라고 알린다', (tester) async {
      await open(tester);
      await send(tester, '   ');

      expect(repo.added, isEmpty);
      expect(find.text(questionBlockedReason(replying: false)), findsOneWidget);
      expect(find.text('답변을 적어야 보낼 수 있어요.'), findsOneWidget);
    });

    testWidgets('이 질문에, 빈칸을 걷고, 내 이름으로 보내고 칸을 비운다', (tester) async {
      await open(tester);
      await send(tester, '  맞는 표현이에요 ');

      final (postId, comment) = repo.added.single;
      expect(postId, 'q1');
      expect(comment.content, '맞는 표현이에요');
      expect(comment.authorId, 'me');
      expect(comment.authorNickname, '앵무');
      expect(comment.parentId, isNull);
      expect(comment.postType, 'question');
      expect(inputText(tester), isEmpty);
      expect(find.text('맞는 표현이에요'), findsOneWidget);
    });

    testWidgets('이름이 없는 사람은 알 수 없음으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await send(tester, '맞아요');
      expect(repo.added.single.$2.authorNickname, commentUnknownNickname);
    });

    testWidgets('로그인하지 않았으면 보내지 않고 알리며 쓴 글은 그대로 둔다', (tester) async {
      user.user = null;
      await open(tester);
      await send(tester, '맞아요');

      expect(repo.added, isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(inputText(tester), '맞아요');
    });

    testWidgets('못 올렸으면 쓴 글을 돌려주고 알린다(원문 감춤)', (tester) async {
      repo.failure = Exception('INTERNAL boom');
      await open(tester);
      await send(tester, '  맞는 표현이에요 ');

      expect(inputText(tester), '맞는 표현이에요');
      expect(find.text(communityErrorText(CommunityJob.write, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
    });
  });

  group('답글', () {
    Future<void> tapReply(WidgetTester tester) async {
      await tester.tap(find.text(CommentReplyButton.label));
      await settle(tester);
    }

    testWidgets('답글 쓰기를 누르면 누구에게 다는지 보이고 안내가 답글로 바뀐다', (tester) async {
      await open(tester);
      await tapReply(tester);

      // 게시판·투표와 같은 말이다.
      expect(find.text(replyingToLabel('답하는새')), findsOneWidget);
      expect(inputHint(tester), questionInputHint(replying: true));
    });

    testWidgets('보내면 그 답변의 답글로 올라가고 답글 상태가 풀린다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await send(tester, '고마워요');

      final (postId, comment) = repo.added.single;
      expect(postId, 'q1');
      expect(comment.parentId, 'a1');
      expect(find.text(replyingToLabel('답하는새')), findsNothing);
      expect(inputHint(tester), questionInputHint(replying: false));
    });

    testWidgets('답글을 빈 채로 보내려 하면 답글을 적으라고 알린다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await send(tester, '');

      expect(repo.added, isEmpty);
      expect(find.text('답글을 적어야 보낼 수 있어요.'), findsOneWidget);
    });

    testWidgets('닫기를 누르면 답변으로 돌아간다', (tester) async {
      await open(tester);
      await tapReply(tester);
      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      expect(find.text(replyingToLabel('답하는새')), findsNothing);

      await send(tester, '그냥 답변');
      expect(repo.added.single.$2.parentId, isNull);
    });
  });

  group('공감과 답변 좋아요', () {
    testWidgets('질문 공감을 누르면 이 질문에 내 이름으로 켠다', (tester) async {
      await open(tester);
      await tester.tap(find.text('공감 1'));
      await settle(tester);
      expect(repo.calls, contains('like q1 me true'));
    });

    testWidgets('답변 좋아요를 누르면 이 질문의 그 답변에 내 이름으로 켠다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('좋아요'));
      await settle(tester);
      expect(repo.calls, contains('comment-like q1 a1 me true'));
    });

    // 게시판·투표는 같은 때에 아무 말이 없다(결함 후보, refactor-notes 360).
    testWidgets('로그인하지 않고 답변 좋아요를 누르면 알리고 서버에 가지 않는다', (tester) async {
      user.user = null;
      await open(tester);
      await tester.tap(find.byTooltip('좋아요'));
      await settle(tester);

      expect(repo.calls.where((c) => c.startsWith('comment-like')), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });
  });
}
