// 글 옵션 시트: 누가 무엇을 할 수 있는지, 지우기가 무엇을 부르는지
// (정리 잡 반복 342).
//
// `post_options_sheet.dart`는 게시판·투표·질문이 같이 쓰는 한 곳인데
// (6차 반복 94) 테스트는 글자만 봤고(`community_delete_confirm_test`) 이
// 파일은 한 줄도 돌지 않았다(28줄). 깨지면 조용하다 - 남의 글에 '지우기'가
// 뜨거나, 취소했는데 지워지거나, 지운 글 화면에 그대로 남는다.
//
// 지우기는 `CommunityProvider`의 확장 메서드라 가짜 Provider로 바꿀 수 없다
// (반복 341). 진짜 Provider에 가짜 저장소를 끼운다.
//
// 실행: flutter test test/features/community/post_options_sheet_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/board/presentation/board_write_screen.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_options_sheet.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 무엇이 어떤 차례로 불렸는지. 저장소와 사진 서비스가 같이 적는다.
final _calls = <String>[];

class _Repo extends CommunityRepository {
  _Repo(this.posts) : super(firestore: FakeFirebaseFirestore());

  final List<Post> posts;
  bool succeed = true;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(posts: posts, lastDocument: null, hasMore: false);

  @override
  Future<void> deletePost(String postId) async {
    _calls.add('delete $postId');
    if (!succeed) throw StateError('서버 실패');
  }
}

class _Images extends CommunityImageService {
  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async =>
      _calls.add('images ${imageUrls.join(',')}');
}

Post _post({String author = 'me', List<String> images = const []}) => Post(
      id: 'p1',
      postType: 'board',
      category: '자유',
      title: '제목',
      content: '내용',
      authorId: author,
      authorNickname: '앵무',
      hasImage: images.isNotEmpty,
      imageUrls: images,
      snippet: '내용',
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider provider;

  setUp(() {
    user = _User();
    _calls.clear();
  });

  /// 목록에서 글을 열고 더보기를 누른 데까지. [known]이 거짓이면 Provider가
  /// 그 글을 모른다(목록에 없다).
  Future<void> openSheet(WidgetTester tester, Post post,
      {String kind = '글', bool known = true}) async {
    repo = _Repo(known ? [post] : const []);
    provider = CommunityProvider(
      repository: repo,
      imageService: _Images(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    await tester.runAsync(() => provider.fetchPosts(refresh: true));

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
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(
                  body: Builder(
                    builder: (context) => TextButton(
                      onPressed: () => showPostOptionsSheet(
                          context: context, post: post, kind: kind),
                      child: const Text('더보기'),
                    ),
                  ),
                ),
              )),
              child: const Text('목록'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('더보기'));
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> confirmDelete(WidgetTester tester) async {
    await tapRow(tester, '지우기');
    await tester.tap(find.byKey(const ValueKey('delete-post-confirm-ok')));
    await tester.pumpAndSettle();
  }

  group('누가 무엇을 할 수 있나', () {
    testWidgets('내 글: 고치기·지우기만', (tester) async {
      await openSheet(tester, _post());
      expect(find.text('고치기'), findsOneWidget);
      expect(find.text('지우기'), findsOneWidget);
      expect(find.text('차단'), findsNothing);
      expect(find.text('신고'), findsNothing);
      expect(tester.getTopLeft(find.text('고치기')).dy,
          lessThan(tester.getTopLeft(find.text('지우기')).dy));
    });

    testWidgets('남의 글: 차단·신고만', (tester) async {
      await openSheet(tester, _post(author: 'them'));
      expect(find.text('차단'), findsOneWidget);
      expect(find.text('신고'), findsOneWidget);
      expect(find.text('고치기'), findsNothing);
      expect(find.text('지우기'), findsNothing);
    });

    testWidgets('로그인하지 않았으면 남의 글로 본다', (tester) async {
      user.user = null;
      await openSheet(tester, _post());
      expect(find.text('고치기'), findsNothing);
      expect(find.text('지우기'), findsNothing);
      expect(find.text('신고'), findsOneWidget);
    });
  });

  // 셋(글·투표·질문) 다 같은 글쓰기 화면을 고치기로 연다.
  testWidgets('고치기를 누르면 그 글을 담아 글쓰기 화면을 연다', (tester) async {
    final post = _post();
    await openSheet(tester, post);
    await tester.tap(find.text('고치기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final screen =
        tester.widget<BoardWriteScreen>(find.byType(BoardWriteScreen));
    expect(screen.editPost, same(post));
    expect(_calls, isEmpty);
  });

  group('지우기', () {
    testWidgets('그 화면이 부르는 이름으로 묻고, 취소하면 지우지 않는다', (tester) async {
      await openSheet(tester, _post(), kind: '투표');
      await tapRow(tester, '지우기');
      expect(find.byKey(const ValueKey('delete-post-confirm')), findsOneWidget);
      expect(find.text('투표 지우기'), findsOneWidget);
      expect(find.text('이 투표를 지울까요?\n지우면 되돌릴 수 없어요.'), findsOneWidget);
      expect(_calls, isEmpty, reason: '묻기만 했다');

      await tapRow(tester, '취소');
      expect(_calls, isEmpty);
      expect(find.text('더보기'), findsOneWidget, reason: '글 화면에 그대로 있다');
    });

    // 지워진 글을 보고 있을 까닭이 없다.
    testWidgets('지우기를 누르면 그 글을 한 번 지우고, 알리고, 글 화면을 닫는다', (tester) async {
      await openSheet(tester, _post());
      await confirmDelete(tester);

      expect(_calls, ['delete p1']);
      expect(find.text(postDeletedMessage('글')), findsOneWidget);
      expect(find.text('더보기'), findsNothing);
      expect(find.text('목록'), findsOneWidget);
    });

    for (final (kind, message) in [
      ('글', '글을 지웠어요.'),
      ('투표', '투표를 지웠어요.'),
      ('질문', '질문을 지웠어요.'),
    ]) {
      testWidgets('$kind 화면에서는 "$message"', (tester) async {
        await openSheet(tester, _post(), kind: kind);
        await confirmDelete(tester);
        expect(find.text(message), findsOneWidget);
      });
    }

    // 글이 먼저 사라지면 지우다 끊겼을 때 가리키는 곳 없는 사진이 남는다.
    testWidgets('사진이 있으면 사진을 먼저 지운다', (tester) async {
      await openSheet(tester, _post(images: ['u1', 'u2']));
      await confirmDelete(tester);
      expect(_calls, ['images u1,u2', 'delete p1']);
    });

    testWidgets('못 지웠으면 지웠다고 하지 않고 글 화면에 그대로 둔다', (tester) async {
      await openSheet(tester, _post());
      repo.succeed = false;
      await confirmDelete(tester);

      expect(find.text(deleteFailedMessage), findsOneWidget);
      expect(find.text(postDeletedMessage('글')), findsNothing);
      expect(find.text('더보기'), findsOneWidget);
    });

    // 목록을 다시 읽은 뒤라 그 글이 목록에 없을 때다(주소로 바로 들어온 글도).
    testWidgets('목록에 없는 글이면 서버를 부르지 않고 못 지웠다고 알린다', (tester) async {
      await openSheet(tester, _post(), known: false);
      await confirmDelete(tester);

      expect(_calls, isEmpty);
      expect(find.text(deleteFailedMessage), findsOneWidget);
      expect(find.text('더보기'), findsOneWidget);
    });
  });
}
