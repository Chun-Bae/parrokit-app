// 게시판·질문·투표 목록을 못 불러왔을 때(손님 눈 목록 28 '포2').
//
// 묶는 약속:
// - 못 불러왔으면 '아직 질문이 없어요'가 아니라 못 불러왔다고 한다
// - 인터넷이 돌아오면 누르지 않아도 다시 부른다. 끊긴 동안은 부르지 않는다
// - 정말 없으면 전처럼 없다고 한다
//
// 실행: flutter test test/features/community/list_load_failed_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  Object? failure;
  int reads = 0;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    reads++;
    final error = failure;
    if (error != null) throw error;
    return const PostPage(posts: [], lastDocument: null, hasMore: false);
  }
}

void main() {
  late _Repo repo;
  late bool online;

  setUp(() {
    repo = _Repo();
    online = false;
    final original = internetLookup;
    internetLookup = () async => online;
    addTearDown(() => internetLookup = original);
  });

  Future<void> open(WidgetTester tester) async {
    final community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    addTearDown(community.dispose);
    await community.fetchPosts(postType: 'question', refresh: true);
    await tester.pumpWidget(ChangeNotifierProvider<CommunityProvider>.value(
      value: community,
      child: const MaterialApp(
        home: Scaffold(
          body: PostListEmptyState(
            icon: Icons.help_outline,
            title: '아직 질문이 없어요.',
            description: '첫 질문을 올려 보세요.',
          ),
        ),
      ),
    ));
  }

  testWidgets('끊겨서 못 불러오면 없다고 하지 않고, 이어지면 스스로 다시 부른다', (tester) async {
    repo.failure = Exception('[cloud_firestore/unavailable] offline');
    await open(tester);
    expect(find.text('아직 질문이 없어요.'), findsNothing);
    expect(find.text(loadFailedMessage), findsOneWidget);
    expect(find.text('인터넷 연결을 확인해 주세요.'), findsOneWidget);

    await tester.pump(LoadFailedState.checkEvery);
    await tester.pump(LoadFailedState.checkEvery);
    expect(repo.reads, 1, reason: '끊긴 동안은 부르지 않는다');

    online = true;
    repo.failure = null;
    await tester.pump(LoadFailedState.checkEvery);
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.text('아직 질문이 없어요.'), findsOneWidget);
    expect(find.text(loadFailedMessage), findsNothing);
  });

  testWidgets('인터넷 탓이 아니면 스스로 되풀이하지 않고, 단추로 다시 부른다', (tester) async {
    online = true;
    repo.failure = Exception('boom');
    await open(tester);
    await tester.pump(LoadFailedState.checkEvery * 3);
    expect(repo.reads, 1);

    repo.failure = null;
    await tester.tap(find.text('다시 불러오기'));
    await tester.pumpAndSettle();
    expect(find.text('아직 질문이 없어요.'), findsOneWidget);
  });

  testWidgets('정말 없으면 없다고 한다', (tester) async {
    await open(tester);
    expect(find.text('아직 질문이 없어요.'), findsOneWidget);
    expect(find.text(loadFailedMessage), findsNothing);
  });
}
