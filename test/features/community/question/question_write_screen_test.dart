// 질문하기 화면에서 '질문하기'를 누르면(정리 잡 반복 356).
//
// 크래커를 걸고 올리는 자리다. 규칙(막는 까닭·글 id·한도)은 조각마다 묶여 있었지만
// 화면은 그려진 적이 없었다(176줄 중 8줄). 틀리면
// - 건 크래커와 올라간 크래커가 다르다
// - 실패해 다시 눌렀는데 글 id가 달라 **크래커가 두 번 깎이고 질문이 둘 올라간다**
// - 올리는 동안 한 번 더 나간다
// - 못 올렸는데 화면이 닫혀 쓴 글이 사라진다
//
// 실행: flutter test test/features/community/question/question_write_screen_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/question/presentation/question_limits.dart';
import 'package:parrokit/features/community/question/presentation/question_write_screen.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

typedef _Sent = ({Post post, String author, int reward});

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(
      id: 'me',
      displayName: '앵무',
      photoUrl: 'https://example.com/me.png',
      crackers: 5000);

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버로 갈 질문을 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final sent = <_Sent>[];

  /// 다음 등록이 던질 것. null이면 올라간다.
  Object? failure;

  /// 채워 두면 등록이 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  @override
  Future<Post> addQuestion(
      Post post, String userId, int requiredCrackers) async {
    sent.add((post: post, author: userId, reward: requiredCrackers));
    await gate?.future;
    final error = failure;
    if (error != null) throw error;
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
  late CommunityProvider community;

  setUp(() {
    user = _User();
    repo = _Repo();
    community = CommunityProvider(
      repository: repo,
      imageService: CommunityImageService(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 질문 목록에서 글쓰기로 들어온 꼴. 닫히면 '질문 목록'이 보인다.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1000);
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
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const QuestionWriteScreen())),
                child: const Text('질문 목록'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('질문 목록'));
    await tester.pumpAndSettle();
    expect(find.byType(QuestionWriteScreen), findsOneWidget);
  }

  Future<void> write(WidgetTester tester,
      {String title = '  이 표현 맞나요  ', String content = ' 문맥이 궁금해요 '}) async {
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byType(TextField).at(1), content);
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  bool enabled(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed !=
      null;

  /// 슬라이더를 끝까지 민다.
  Future<void> slideToMax(WidgetTester tester, int index) async {
    await tester.drag(find.byType(Slider).at(index), const Offset(600, 0));
    await tester.pump();
  }

  /// 지금 자판이 가 있는 칸의 글 칸 차례. 없으면 -1.
  int focusedField(WidgetTester tester) => tester
      .stateList<EditableTextState>(find.byType(EditableText))
      .toList()
      .indexWhere((field) => field.widget.focusNode.hasFocus);

  testWidgets('제목에서 다음을 누르면 본문으로 가고, 본문 칸은 세 줄로 시작한다', (tester) async {
    await open(tester);
    // 넓은 화면에서는 안내 글이 한 줄에 다 들어가 칸이 한 줄 높이였다. 테스트
    // 글꼴은 진짜보다 넓어 높이로는 못 잰다.
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).minLines, 3);
    expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).textInputAction,
        TextInputAction.next);
    await tester.showKeyboard(find.byType(TextField).at(0));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focusedField(tester), 1);
  });

  group('올릴 수 없으면 올리지 않고 까닭을 말한다', () {
    testWidgets('제목이 비었을 때', (tester) async {
      await open(tester);
      // 아래 줄에 미리 적혀 있다.
      expect(
          tester
              .widget<Text>(
                  find.byKey(const ValueKey('question-blocked-reason')))
              .data,
          writeNeedsTitleMessage);

      await submit(tester);
      expect(repo.sent, isEmpty);
      // 아래 줄과 알림, 두 곳에 보인다.
      expect(find.text(writeNeedsTitleMessage), findsNWidgets(2));
      expect(find.byType(QuestionWriteScreen), findsOneWidget);
    });

    testWidgets('내용이 비었을 때', (tester) async {
      await open(tester);
      await write(tester, content: '   ');
      await submit(tester);

      expect(repo.sent, isEmpty);
      expect(find.text(writeNeedsContentMessage), findsNWidgets(2));
    });

    testWidgets('다 적으면 아래 줄의 까닭이 걷힌다', (tester) async {
      await open(tester);
      await write(tester);
      expect(
          find.byKey(const ValueKey('question-blocked-reason')), findsNothing);
    });

    testWidgets('로그인하지 않았을 때는 창으로 알린다', (tester) async {
      user.user = null;
      await open(tester);
      await write(tester);
      await submit(tester);

      expect(repo.sent, isEmpty);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });

    testWidgets('건 크래커보다 가진 것이 적을 때', (tester) async {
      user.user = const AppUser(id: 'me', crackers: 50);
      await open(tester);
      await write(tester);
      // 누르기 전에 이미 모자란다고 적혀 있다.
      expect(
          tester.widget<Text>(find.byKey(const ValueKey('reward-note'))).data,
          rewardNote(50, questionMinReward));

      await submit(tester);
      expect(repo.sent, isEmpty);
      expect(find.text('크래커가 모자라요. (가진 크래커 50개)'), findsOneWidget);
      expect(find.byType(QuestionWriteScreen), findsOneWidget);
    });
  });

  group('올리면', () {
    testWidgets('적은 글과 건 크래커·마감이 그대로 간다', (tester) async {
      await open(tester);
      await write(tester);
      final before = DateTime.now();
      await submit(tester);
      final after = DateTime.now();

      expect(repo.sent, hasLength(1));
      final (:post, :author, :reward) = repo.sent.single;
      // 앞뒤 빈칸은 걷는다.
      expect(post.title, '이 표현 맞나요');
      expect(post.content, '문맥이 궁금해요');
      expect(post.postType, 'question');
      expect(post.category, 'Q&A');
      expect(post.questionStatus, 'waiting');
      expect(post.id, isNotEmpty);
      // 누가 올렸나
      expect(author, 'me');
      expect(post.authorId, 'me');
      expect(post.authorNickname, '앵무');
      expect(post.authorAvatarUrl, 'https://example.com/me.png');
      // 손대지 않으면 가장 적은 보상, 사흘 뒤 마감
      expect(reward, questionMinReward);
      expect(post.rewardCrackers, questionMinReward);
      expect(post.expireAt!.isBefore(before.add(const Duration(days: 3))),
          isFalse);
      expect(
          post.expireAt!.isAfter(after.add(const Duration(days: 3))), isFalse);
    });

    testWidgets('올라가면 화면을 닫는다', (tester) async {
      await open(tester);
      await write(tester);
      await submit(tester);
      await tester.pumpAndSettle();

      expect(find.byType(QuestionWriteScreen), findsNothing);
      expect(find.text('질문 목록'), findsOneWidget);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsNothing);
    });

    testWidgets('이름이 없는 사람은 익명으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me', crackers: 5000);
      await open(tester);
      await write(tester);
      await submit(tester);

      expect(repo.sent.single.post.authorNickname, commentUnknownNickname);
      expect(repo.sent.single.post.authorAvatarUrl, isNull);
    });

    testWidgets('보상을 끝까지 올리면 그 값이 보이고 그 값으로 간다', (tester) async {
      await open(tester);
      await write(tester);
      await slideToMax(tester, 0);
      expect(find.text('5,000'), findsOneWidget);

      await submit(tester);
      expect(repo.sent.single.reward, questionMaxReward);
      expect(repo.sent.single.post.rewardCrackers, questionMaxReward);
    });

    // 1700이 1699로 잘려 서버가 거절했다. 500·900·1700·2800·3300·3800은 몇 번을
    // 눌러도 못 올렸다(손님 눈 목록 30 '푸2').
    testWidgets('보상은 어느 눈금에서도 100 단위다', (tester) async {
      await open(tester);
      await write(tester);
      final shown = <String>[];
      for (var i = 0; i <= questionRewardDivisions; i++) {
        final slider = tester.widget<Slider>(find.byType(Slider).first);
        // 슬라이더가 눈금을 값으로 바꾸는 식 그대로.
        slider.onChanged!(
            i / questionRewardDivisions * (slider.max - slider.min) +
                slider.min);
        await tester.pump();
        shown.add(tester
            .widget<Slider>(find.byType(Slider).first)
            .value
            .toInt()
            .toString());
      }
      expect(shown, [
        for (var r = questionMinReward;
            r <= questionMaxReward;
            r += questionRewardStep)
          '$r'
      ]);
    });

    testWidgets('보상을 올려 가진 것을 넘으면 막힌다', (tester) async {
      user.user = const AppUser(id: 'me', crackers: 4900);
      await open(tester);
      await write(tester);
      await slideToMax(tester, 0);
      expect(
          tester.widget<Text>(find.byKey(const ValueKey('reward-note'))).data,
          rewardNote(4900, questionMaxReward));

      await submit(tester);
      expect(repo.sent, isEmpty);
    });

    testWidgets('마감을 끝까지 늘리면 그 날수로 간다', (tester) async {
      await open(tester);
      await write(tester);
      expect(find.text('3일 뒤'), findsOneWidget);
      await slideToMax(tester, 1);
      expect(find.text('$questionMaxDeadlineDays일 뒤'), findsOneWidget);

      final before = DateTime.now();
      await submit(tester);
      final after = DateTime.now();
      final expireAt = repo.sent.single.post.expireAt!;
      const days = Duration(days: questionMaxDeadlineDays);
      expect(expireAt.isBefore(before.add(days)), isFalse);
      expect(expireAt.isAfter(after.add(days)), isFalse);
    });
  });

  group('못 올렸을 때', () {
    testWidgets('창으로 알리고(원문은 감춘다) 화면과 글을 그대로 둔다', (tester) async {
      repo.failure = Exception('DEADLINE_EXCEEDED createQuestion');
      await open(tester);
      await write(tester);
      await submit(tester);

      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityErrorText(CommunityJob.write, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('DEADLINE'), findsNothing);
      expect(find.byType(QuestionWriteScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
      await tester.pumpAndSettle();
      expect(find.byType(QuestionWriteScreen), findsOneWidget);
      expect(find.text('  이 표현 맞나요  '), findsOneWidget);
      // 도는 표시가 걷히고 다시 누를 수 있다.
      expect(find.widgetWithText(ElevatedButton, '질문하기'), findsOneWidget);
      expect(enabled(tester), isTrue);
    });

    Future<void> failThenClose(WidgetTester tester) async {
      repo.failure = Exception('timeout');
      await open(tester);
      await write(tester);
      await submit(tester);
      await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
      await tester.pumpAndSettle();
    }

    // 끊겼지만 서버에서는 올라갔을 수 있다. id가 같아야 서버가 거른다.
    testWidgets('그대로 다시 누르면 같은 글 id로 간다', (tester) async {
      await failThenClose(tester);
      await submit(tester);

      expect(repo.sent, hasLength(2));
      expect(repo.sent[1].post.id, repo.sent[0].post.id);
    });

    testWidgets('글을 고쳐 누르면 다른 글 id로 간다', (tester) async {
      await failThenClose(tester);
      await write(tester, content: '다시 적은 내용');
      await submit(tester);

      expect(repo.sent, hasLength(2));
      expect(repo.sent[1].post.id, isNot(repo.sent[0].post.id));
    });

    testWidgets('건 크래커를 바꿔 누르면 다른 글 id로 간다', (tester) async {
      await failThenClose(tester);
      await slideToMax(tester, 0);
      await submit(tester);

      expect(repo.sent, hasLength(2));
      expect(repo.sent[1].post.id, isNot(repo.sent[0].post.id));
    });
  });

  testWidgets('올리는 동안에는 단추가 꺼져 한 번만 나간다', (tester) async {
    repo.gate = Completer<void>();
    await open(tester);
    await write(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    expect(enabled(tester), isFalse);
    expect(
        find.descendant(
            of: find.byType(ElevatedButton),
            matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);

    await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
    await tester.pump();
    expect(repo.sent, hasLength(1));

    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(QuestionWriteScreen), findsNothing);
  });

  testWidgets('긴 제목은 접혀서 다 보인다', (tester) async {
    await open(tester);
    final field = find.byType(TextField).at(0);
    final oneLine = tester.getSize(field).height;
    await tester.enterText(field,
        'What does it mean when someone says break a leg before a show?');
    await tester.pump();
    expect(tester.getSize(field).height, greaterThan(oneLine));
  });

  testWidgets('내용의 글자 수를 아래에 적는다', (tester) async {
    await open(tester);
    expect(find.text('0자'), findsOneWidget);
    await write(tester, content: '다섯 글자요');
    expect(find.text('6자'), findsOneWidget);
  });

  group('닫기', () {
    testWidgets('쓴 것이 없으면 바로 닫힌다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();

      expect(find.byType(QuestionWriteScreen), findsNothing);
    });

    testWidgets('쓴 것이 있으면 버릴지 묻고, 계속 쓰면 그대로 둔다', (tester) async {
      await open(tester);
      await write(tester);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();

      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-keep')));
      await tester.pumpAndSettle();
      expect(find.byType(QuestionWriteScreen), findsOneWidget);
      expect(repo.sent, isEmpty);
    });
  });

  testWidgets('올리는 사이에 화면이 사라져도 넘어지지 않는다', (tester) async {
    repo.gate = Completer<void>();
    await open(tester);
    await write(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    repo.gate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(repo.sent, hasLength(1));
  });
}
