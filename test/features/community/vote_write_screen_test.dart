// 투표 만들기 화면에서 항목을 넣고 빼고, 마감을 고르고, 올리면(정리 잡 반복 358).
//
// 막는 까닭의 글은 묶여 있었지만(`vote_write_blocked_reason_test`) 항목 넣고 빼기·
// 마감 고르기·올리기는 한 줄도 돌지 않았다. 틀리면
// - 적은 항목과 다른 차례·다른 글로 올라간다(투표는 올린 뒤에 못 고친다)
// - 고른 마감이 아니라 늘 사흘 뒤에 끝난다
// - 못 올렸는데 화면이 닫혀 적은 항목이 다 사라진다
//
// 실행: flutter test test/features/community/vote_write_screen_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/vote/presentation/vote_write_screen.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(
      id: 'me', displayName: '앵무', photoUrl: 'https://example.com/me.png');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 올리는 투표를 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final added = <Post>[];

  /// 다음 올리기가 던질 것. null이면 올라간다.
  Object? failure;

  /// 채워 두면 올리기가 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  @override
  Future<Post> addPost(Post post) async {
    added.add(post);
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

class _Images extends CommunityImageService {
  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async {}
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

/// 항목마다 붙는 빼기 단추. 화면 읽기가 어느 것인지 알게 번호까지 이름이다.
final _removeOption = find.byWidgetPredicate(
    (w) => w is IconButton && RegExp(r'^항목 \d 빼기$').hasMatch(w.tooltip ?? ''));

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;
  late _Notifications notifications;

  setUp(() {
    user = _User();
    notifications = _Notifications();
    repo = _Repo();
    community = CommunityProvider(
      repository: repo,
      imageService: _Images(),
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 투표 목록에서 만들기로 들어온 꼴. 닫히면 '투표 목록'이 보인다.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
        ChangeNotifierProvider<CommunityNotificationProvider>.value(
            value: notifications),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const VoteWriteScreen())),
                child: const Text('투표 목록'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('투표 목록'));
    await tester.pumpAndSettle();
    expect(find.byType(VoteWriteScreen), findsOneWidget);
  }

  /// 칸 차례: 제목, 설명, 그다음이 항목들.
  int optionCount(WidgetTester tester) =>
      find.byType(TextField).evaluate().length - 2;

  Future<void> writeOption(WidgetTester tester, int index, String text) async {
    await tester.enterText(find.byType(TextField).at(2 + index), text);
    await tester.pump();
  }

  Future<void> writeAll(WidgetTester tester,
      {List<String> options = const ['  미드 ', ' 영드  ']}) async {
    await tester.enterText(find.byType(TextField).at(0), '  뭐가 더 좋아요  ');
    await tester.enterText(find.byType(TextField).at(1), ' 쉐도잉 하기에 ');
    for (var i = 0; i < options.length; i++) {
      await writeOption(tester, i, options[i]);
    }
    await tester.pump();
  }

  Future<void> addOption(WidgetTester tester) async {
    await tester.ensureVisible(find.text('항목 추가하기'));
    await tester.tap(find.text('항목 추가하기'));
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

  /// 마감 고르는 휠을 열어 [days]일만큼 뒤로 굴린다(한 칸 32).
  Future<void> rollDeadline(WidgetTester tester, int days) async {
    await tester.tap(find.text('3일 뒤'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoPicker), findsOneWidget);
    await tester.drag(find.byType(CupertinoPicker), Offset(0, -32.0 * days));
    await tester.pumpAndSettle();
  }

  // 힌트가 진한 회색이라 이미 적힌 글처럼 보였다(손님 눈 목록 28 '구2', 12-26).
  testWidgets('빈 칸의 힌트는 게시판·질문 쓰기처럼 흐리다', (tester) async {
    await open(tester);
    final faint =
        tester.element(find.byType(VoteWriteScreen)).tokens.textDisabled;
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields, hasLength(4));
    for (final field in fields) {
      expect(field.decoration?.hintStyle?.color, faint,
          reason: field.decoration?.hintText);
      expect(field.style?.color, isNot(faint));
    }
  });

  // 한 줄로 두면 앞부분이 왼쪽으로 밀려 나가, 올리기 전에 다시 읽을 수 없었다
  // (손님 눈 목록 42 '머3', 12-27 에뮬레이터).
  testWidgets('긴 제목과 항목은 접혀서 다 보인다', (tester) async {
    await open(tester);
    double height(int index) =>
        tester.getSize(find.byType(TextField).at(index)).height;
    final title = height(0), option = height(2);
    await tester.enterText(find.byType(TextField).at(0),
        'Which one helps your English more these days, movies or books?');
    await writeOption(
        tester, 0, 'Watching a whole movie without any subtitles at all\n');
    expect(height(0), greaterThan(title));
    expect(height(2), greaterThan(option));
    // 줄바꿈 글자는 들어가지 않는다.
    expect(find.text('Watching a whole movie without any subtitles at all'),
        findsOneWidget);
  });

  testWidgets('같은 항목이 둘이면 까닭을 적고 올리지 않는다', (tester) async {
    await open(tester);
    await writeAll(tester, options: ['미드', ' 미드']);
    expect(find.text(writeSameOptionsMessage), findsOneWidget);
    await submit(tester);
    expect(repo.added, isEmpty);

    await writeOption(tester, 1, '영드');
    expect(find.byKey(const ValueKey('vote-blocked-reason')), findsNothing);
  });

  testWidgets('마감을 고르러 가면 자판이 내려가고 다시 올라오지 않는다', (tester) async {
    await open(tester);
    await tester.tap(find.byType(TextField).at(2));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await rollDeadline(tester, 2);
    await tester.tap(find.widgetWithText(CupertinoButton, '완료'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  /// 지금 자판이 가 있는 칸의 글 칸 차례. 없으면 -1.
  int focusedField(WidgetTester tester) => tester
      .stateList<EditableTextState>(find.byType(EditableText))
      .toList()
      .indexWhere((field) => field.widget.focusNode.hasFocus);

  testWidgets('다음을 누르면 제목·본문·항목 차례로 가고, 마지막 항목에서 끝난다', (tester) async {
    await open(tester);
    await addOption(tester);
    expect(tester.getSize(find.byType(TextField).at(1)).height,
        greaterThanOrEqualTo(48));
    Future<void> press(int field, TextInputAction action) async {
      await tester.showKeyboard(find.byType(TextField).at(field));
      expect(
          tester
              .widget<TextField>(find.byType(TextField).at(field))
              .textInputAction,
          action);
      await tester.testTextInput.receiveAction(action);
      await tester.pump();
    }

    await press(0, TextInputAction.next);
    expect(focusedField(tester), 1);
    // 항목이 셋이면 칸마다 빼는 단추가 있다. 거기 멈추지 않는다.
    await press(2, TextInputAction.next);
    expect(focusedField(tester), 3);
    await press(3, TextInputAction.next);
    expect(focusedField(tester), 4);
    await press(4, TextInputAction.done);
    expect(focusedField(tester), -1);

    // 붙인 자판의 Enter도 같다.
    await tester.showKeyboard(find.byType(TextField).at(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(focusedField(tester), 3);
  });

  testWidgets('항목을 더하면 그 칸에 바로 적는다', (tester) async {
    await open(tester);
    await addOption(tester);
    await tester.pump();
    expect(focusedField(tester), 4);
    // 적던 칸을 빼도 넘어지지 않는다.
    await tester.tap(_removeOption.last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(optionCount(tester), 2);
  });

  // 맨 위에 두었더니 다 채우는 순간 줄이 없어지며 적던 칸이 위로 움직였다.
  testWidgets('다 채워 까닭이 걷혀도 적던 칸은 제자리다', (tester) async {
    await open(tester);
    double top() => tester.getTopLeft(find.byType(TextField).at(0)).dy;
    final before = top();
    expect(find.byKey(const ValueKey('vote-blocked-reason')), findsOneWidget);
    await writeAll(tester);
    expect(find.byKey(const ValueKey('vote-blocked-reason')), findsNothing);
    expect(top(), before);
  });

  group('항목 넣고 빼기', () {
    testWidgets('두 칸으로 시작하고, 그때는 뺄 수 없다', (tester) async {
      await open(tester);
      expect(optionCount(tester), minVoteOptions);
      expect(_removeOption, findsNothing);
      expect(find.text('항목 추가하기'), findsOneWidget);
    });

    testWidgets('한도까지 더할 수 있고, 다 차면 더하는 단추가 사라진다', (tester) async {
      await open(tester);
      for (var n = minVoteOptions + 1; n <= maxVoteOptions; n++) {
        await addOption(tester);
        expect(optionCount(tester), n);
      }
      expect(find.text('항목 추가하기'), findsNothing);
      // 둘을 넘으면 칸마다 빼는 단추가 붙는다.
      expect(_removeOption, findsNWidgets(maxVoteOptions));
    });

    testWidgets('가운데 칸을 빼면 그 칸만 빠지고 나머지 글은 그대로다', (tester) async {
      await open(tester);
      await addOption(tester);
      await writeOption(tester, 0, '미드');
      await writeOption(tester, 1, '영드');
      await writeOption(tester, 2, '애니');

      await tester.tap(find.byTooltip('항목 2 빼기'));
      await tester.pump();

      expect(optionCount(tester), 2);
      expect(find.text('미드'), findsOneWidget);
      expect(find.text('영드'), findsNothing);
      expect(find.text('애니'), findsOneWidget);
      // 다시 둘이 되면 빼는 단추가 사라진다.
      expect(_removeOption, findsNothing);
    });

    testWidgets('새로 더한 칸이 비어 있으면 채우라고 하고, 빼면 풀린다', (tester) async {
      await open(tester);
      await writeAll(tester);
      expect(find.byKey(const ValueKey('vote-blocked-reason')), findsNothing);

      await addOption(tester);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('vote-blocked-reason')))
              .data,
          writeNeedsFilledOptionsMessage);
      await submit(tester);
      expect(repo.added, isEmpty);
      // 눌렀을 때도 까닭을 말한다(위 줄과 알림, 두 곳).
      expect(find.text(writeNeedsFilledOptionsMessage), findsNWidgets(2));

      await tester.tap(_removeOption.last);
      await tester.pump();
      expect(find.byKey(const ValueKey('vote-blocked-reason')), findsNothing);
    });
  });

  group('마감 고르기', () {
    testWidgets('굴리고 완료를 누르면 그 날수가 적힌다', (tester) async {
      await open(tester);
      await rollDeadline(tester, 2);
      await tester.tap(find.widgetWithText(CupertinoButton, '완료'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoPicker), findsNothing);
      expect(find.text('5일 뒤'), findsOneWidget);
      expect(find.text('3일 뒤'), findsNothing);
    });

    testWidgets('굴리고 취소를 누르면 그대로다', (tester) async {
      await open(tester);
      await rollDeadline(tester, 2);
      await tester.tap(find.widgetWithText(CupertinoButton, '취소'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoPicker), findsNothing);
      expect(find.text('3일 뒤'), findsOneWidget);
    });

    testWidgets('휠은 지금 고른 날에서 열린다', (tester) async {
      await open(tester);
      await rollDeadline(tester, 2);
      await tester.tap(find.widgetWithText(CupertinoButton, '완료'));
      await tester.pumpAndSettle();

      // 다시 열어 굴리지 않고 완료 → 5일 그대로(1일로 돌아가지 않는다).
      await tester.tap(find.text('5일 뒤'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CupertinoButton, '완료'));
      await tester.pumpAndSettle();
      expect(find.text('5일 뒤'), findsOneWidget);
    });
  });

  group('올리면', () {
    testWidgets('적은 글과 항목이 차례대로 가고 화면을 닫는다', (tester) async {
      await open(tester);
      await addOption(tester);
      await writeAll(tester, options: ['  미드 ', ' 영드  ', '애니']);
      final before = DateTime.now().toUtc();
      await submit(tester);
      final after = DateTime.now().toUtc();
      await tester.pumpAndSettle();

      expect(repo.added, hasLength(1));
      final post = repo.added.single;
      expect(post.title, '뭐가 더 좋아요');
      expect(post.content, '쉐도잉 하기에');
      expect(post.category, '투표');
      expect(post.postType, votePostType);
      expect(post.authorId, 'me');
      expect(post.authorNickname, '앵무');
      // 투표는 프로필 사진을 싣지 않는다(지금 동작).
      expect(post.authorAvatarUrl, isNull);
      // 항목은 적은 차례대로, 빈칸을 걷고, 0표에서 시작한다.
      expect([for (final o in post.voteOptions!) (o.id, o.text, o.count)],
          [('0', '미드', 0), ('1', '영드', 0), ('2', '애니', 0)]);
      // 손대지 않으면 사흘 뒤 마감
      const days = Duration(days: 3);
      expect(post.voteEndTime!.isBefore(before.add(days)), isFalse);
      expect(post.voteEndTime!.isAfter(after.add(days)), isFalse);

      expect(find.byType(VoteWriteScreen), findsNothing);
      expect(find.text('투표 목록'), findsOneWidget);
      expect(notifications.asked, 1);
    });

    testWidgets('고른 마감 날수로 간다', (tester) async {
      await open(tester);
      await writeAll(tester);
      await rollDeadline(tester, 4);
      await tester.tap(find.widgetWithText(CupertinoButton, '완료'));
      await tester.pumpAndSettle();
      expect(find.text('7일 뒤'), findsOneWidget);

      final before = DateTime.now().toUtc();
      await submit(tester);
      final after = DateTime.now().toUtc();

      const days = Duration(days: 7);
      final end = repo.added.single.voteEndTime!;
      expect(end.isBefore(before.add(days)), isFalse);
      expect(end.isAfter(after.add(days)), isFalse);
    });

    testWidgets('뺀 항목은 가지 않고 번호는 다시 0부터 매긴다', (tester) async {
      await open(tester);
      await addOption(tester);
      await writeAll(tester, options: ['미드', '영드', '애니']);
      await tester.tap(find.byTooltip('항목 1 빼기'));
      await tester.pump();
      await submit(tester);

      expect([for (final o in repo.added.single.voteOptions!) (o.id, o.text)],
          [('0', '영드'), ('1', '애니')]);
    });

    testWidgets('이름이 없는 사람은 익명으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await writeAll(tester);
      await submit(tester);

      expect(repo.added.single.authorNickname, commentUnknownNickname);
    });

    testWidgets('올리는 동안에는 단추가 꺼져 한 번만 나간다', (tester) async {
      repo.gate = Completer<void>();
      await open(tester);
      await writeAll(tester);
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
      expect(repo.added, hasLength(1));

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(VoteWriteScreen), findsNothing);
    });
  });

  group('올리지 못하면', () {
    testWidgets('로그인하지 않았을 때는 창으로 알리고 올리지 않는다', (tester) async {
      user.user = null;
      await open(tester);
      await writeAll(tester);
      await submit(tester);

      expect(repo.added, isEmpty);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });

    testWidgets('서버가 거절하면 창으로 알리고(원문 감춤) 화면과 항목을 그대로 둔다', (tester) async {
      repo.failure = Exception('INTERNAL boom at createPost');
      await open(tester);
      await writeAll(tester);
      await submit(tester);

      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityErrorText(CommunityJob.write, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
      await tester.pumpAndSettle();
      expect(find.byType(VoteWriteScreen), findsOneWidget);
      expect(find.text('  미드 '), findsOneWidget);
      expect(find.text(' 영드  '), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, '투표 올리기'), findsOneWidget);
      expect(enabled(tester), isTrue);

      // 다시 올려도 같은 투표가 둘이 되지 않는다(손님 눈 목록 30 '푸2').
      repo.failure = null;
      await submit(tester);
      await tester.pumpAndSettle();
      expect(repo.added, hasLength(2));
      expect(repo.added.first.id, isNotEmpty);
      expect(repo.added.last.id, repo.added.first.id);
    });
  });

  group('닫기', () {
    testWidgets('적은 것이 없으면 바로 닫힌다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(VoteWriteScreen), findsNothing);
    });

    testWidgets('항목 하나만 적어도 버릴지 묻는다', (tester) async {
      await open(tester);
      await writeOption(tester, 1, '영드');
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();

      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-keep')));
      await tester.pumpAndSettle();
      expect(find.byType(VoteWriteScreen), findsOneWidget);
      expect(repo.added, isEmpty);
    });
  });

  testWidgets('올리는 사이에 화면이 사라져도 넘어지지 않는다', (tester) async {
    repo.gate = Completer<void>();
    await open(tester);
    await writeAll(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    repo.gate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(repo.added, hasLength(1));
  });
}
