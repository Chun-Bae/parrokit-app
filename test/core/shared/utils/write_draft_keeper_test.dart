// 쓰던 글이 앱이 뒤에서 닫혀도 남는지(안드로이드 점검 219번).
//
// 안드로이드는 메모리가 모자라면 뒤에 있는 앱을 닫는다. 글을 쓰다 사진을 고르러 간
// 사이 그렇게 되면 쓰던 글이 통째로 사라졌다. 이제 물러날 때 적어 두고 다시 열면
// 채운다. 틀리면
// - 쓴 글이 사라진다
// - 버렸거나 이미 올린 글이 다시 나온다
// - 다른 계정이 쓰던 글이 보인다
// - 올리다 닫힌 질문이 새 id로 가서 크래커가 두 번 깎인다
import 'dart:convert';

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
import 'package:parrokit/features/community/question/presentation/question_write_screen.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/vote/presentation/vote_write_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me', displayName: '앵무', crackers: 5000);

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final questionIds = <String>[];
  Object? failure;

  @override
  Future<Post> addQuestion(Post post, String userId, int crackers) async {
    questionIds.add(post.id);
    if (failure case final error?) throw error;
    return post;
  }

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      const PostPage(posts: [], lastDocument: null, hasMore: false);
}

void main() {
  late _User user;
  late _Repo repo;

  setUp(() {
    user = _User();
    repo = _Repo();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>(
          create: (_) => CommunityProvider(
            repository: repo,
            imageService: CommunityImageService(),
            userService:
                FirebaseUserService(firestore: FakeFirebaseFirestore()),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => Scaffold(body: screen))),
            child: const Text('목록'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
  }

  /// 앱이 뒤로 간 뒤 시스템이 닫은 꼴. 그때까지 적힌 것만 남긴다.
  Future<void> die(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    final prefs = await SharedPreferences.getInstance();
    final left = {for (final key in prefs.getKeys()) key: prefs.get(key)!};
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues(left);
  }

  Future<List<String>> kept() async => (await SharedPreferences.getInstance())
      .getKeys()
      .where((key) => key.startsWith('write_draft.'))
      .toList();

  Finder field(int index) => find.byType(TextField).at(index);
  String textOf(WidgetTester tester, int index) =>
      tester.widget<TextField>(field(index)).controller!.text;

  testWidgets('게시판: 제목·본문이 돌아온다', (tester) async {
    await open(tester, const BoardWriteScreen());
    await tester.enterText(field(0), '제목');
    await tester.enterText(field(1), '본문');
    await die(tester);
    await open(tester, const BoardWriteScreen());
    expect(textOf(tester, 0), '제목');
    expect(textOf(tester, 1), '본문');
  });

  testWidgets('게시판: 주제·태그도 돌아오고, 없어진 사진은 뺀다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'write_draft.board': jsonEncode({
        'accountId': 'me',
        'draft': {
          'title': '제목',
          'content': '',
          'topic': '꿀팁',
          'tags': ['쉐도잉'],
          'images': ['/없는/사진.png'],
          'picking': true,
        },
      }),
    });
    await open(tester, const BoardWriteScreen());
    expect(find.text('꿀팁'), findsOneWidget);
    expect(find.textContaining('쉐도잉'), findsWidgets);
    expect(find.text('사진 (0/5)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 엔터를 누르지 않은 태그는 앱이 꺼지면 사라졌다(손님 눈 목록 30 '푸2').
  testWidgets('게시판: 엔터를 안 누른 태그도 돌아온다', (tester) async {
    await open(tester, const BoardWriteScreen());
    await tester.tap(find.text('태그'));
    await tester.pump();
    await tester.enterText(field(2), '미드추천');
    await die(tester);
    await open(tester, const BoardWriteScreen());
    expect(textOf(tester, 2), '미드추천');
  });

  testWidgets('버리면 다시 나오지 않는다', (tester) async {
    await open(tester, const BoardWriteScreen());
    await tester.enterText(field(0), '제목');
    await tester.pump();
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.text('목록'), findsOneWidget);
    expect(await kept(), isEmpty);
  });

  testWidgets('알림을 눌러 화면이 닫혀도 남는다', (tester) async {
    await open(tester, const BoardWriteScreen());
    await tester.enterText(field(0), '제목');
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    await open(tester, const BoardWriteScreen());
    expect(textOf(tester, 0), '제목');
  });

  testWidgets('다른 계정이 쓰던 글은 채우지 않고 지운다', (tester) async {
    await open(tester, const BoardWriteScreen());
    await tester.enterText(field(0), '제목');
    await die(tester);
    user.user = const AppUser(id: 'other', displayName: '다른 앵무');
    await open(tester, const BoardWriteScreen());
    expect(textOf(tester, 0), '');
    expect(await kept(), isEmpty);
  });

  testWidgets('질문: 올리다 닫히면 같은 id로 다시 간다', (tester) async {
    await open(tester, const QuestionWriteScreen());
    await tester.enterText(field(0), '제목');
    await tester.enterText(field(1), '본문');
    await tester.pump();
    repo.failure = Exception('답을 못 받음');
    await tester.tap(find.widgetWithText(ElevatedButton, '질문하기'));
    await tester.pumpAndSettle();
    await die(tester);

    await open(tester, const QuestionWriteScreen());
    expect(textOf(tester, 0), '제목');
    expect(textOf(tester, 1), '본문');
    repo.failure = null;
    await tester.tap(find.widgetWithText(ElevatedButton, '질문하기'));
    await tester.pumpAndSettle();
    expect(repo.questionIds, hasLength(2));
    expect(repo.questionIds.toSet(), hasLength(1));
    // 올라갔으니 남기지 않는다.
    expect(await kept(), isEmpty);
  });

  testWidgets('투표: 늘린 항목까지 돌아온다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'write_draft.vote': jsonEncode({
        'accountId': 'me',
        'draft': {
          'title': '제목',
          'content': '본문',
          'options': ['하나', '둘', '셋'],
          'days': 7,
        },
      }),
    });
    await open(tester, const VoteWriteScreen());
    for (final text in ['제목', '본문', '하나', '둘', '셋']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await die(tester);
    final raw =
        (await SharedPreferences.getInstance()).getString('write_draft.vote')!;
    final draft = (jsonDecode(raw) as Map)['draft'] as Map;
    expect(draft['options'], ['하나', '둘', '셋']);
    expect(draft['days'], 7);
  });

  testWidgets('문장 추가: 세 칸과 언어가 돌아온다', (tester) async {
    await open(tester, const AddSentenceScreen(language: 'ja'));
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'こんにちは');
    await tester.enterText(
        find.byKey(const ValueKey('sentence-translation')), '안녕하세요');
    await die(tester);
    await open(tester, const AddSentenceScreen(language: 'en'));
    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('안녕하세요'), findsOneWidget);
    await die(tester);
    final raw = (await SharedPreferences.getInstance())
        .getString('write_draft.sentence')!;
    expect(((jsonDecode(raw) as Map)['draft'] as Map)['language'], 'ja');
  });

  // 공유로 연 창은 앱이 꺼지면 다시 열 길이 없다. 남겨 두기만 하고 채우는 자리가
  // 없어 적던 뜻이 사라졌다(손님 눈 목록 22 '사2', 12-25).
  group('공유로 연 문장 추가', () {
    const shared =
        AddSentenceScreen(language: '영어', initialText: 'See you there.');

    Future<void> typeAndDie(WidgetTester tester) async {
      await open(tester, shared);
      await tester.enterText(
          find.byKey(const ValueKey('sentence-translation')), '거기서 봐');
      await die(tester);
    }

    testWidgets('문장 추가를 열면 이어서 쓰고, 버리면 다시 나오지 않는다', (tester) async {
      await typeAndDie(tester);
      await open(tester, const AddSentenceScreen(language: '영어'));
      expect(find.text('See you there.'), findsOneWidget);
      expect(find.text('거기서 봐'), findsOneWidget);
      expect(await kept(), ['write_draft.sentence']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('draft-discard')));
      await tester.pumpAndSettle();
      expect(await kept(), isEmpty);
    });

    testWidgets('같은 글을 다시 공유하면 적던 뜻이 돌아온다', (tester) async {
      await typeAndDie(tester);
      await open(tester, shared);
      expect(find.text('거기서 봐'), findsOneWidget);
    });

    testWidgets('다른 글을 공유하면 새 글만 있다', (tester) async {
      await typeAndDie(tester);
      await open(tester,
          const AddSentenceScreen(language: '영어', initialText: 'Good night.'));
      expect(find.text('Good night.'), findsOneWidget);
      expect(find.text('거기서 봐'), findsNothing);
    });

    testWidgets('문장 추가에서 쓰던 글이 있으면 그것이 먼저다', (tester) async {
      await open(tester, const AddSentenceScreen(language: '영어'));
      await tester.enterText(
          find.byKey(const ValueKey('sentence-text')), 'half');
      await die(tester);
      await typeAndDie(tester);
      await open(tester, const AddSentenceScreen(language: '영어'));
      expect(find.text('half'), findsOneWidget);
      expect(find.text('See you there.'), findsNothing);
    });
  });
}
