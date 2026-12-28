// 차단한 사용자 화면에서 닉네임으로 차단하고, 차단을 풀면(정리 잡 반복 365).
//
// 단추가 언제 켜지는지만 묶여 있었고(`blocked_users_screen_test`) 차단·풀기를
// 누른 뒤는 한 줄도 돌지 않았다. 틀리면
// - 차단했는데 그 사람 글이 목록에 그대로 남는다(글 목록을 다시 안 읽는다)
// - 못 했는데 '차단했어요'라 한다
// - 나를 차단한다
//
// 실행: flutter test test/features/community/block/blocked_users_actions_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/domain/entities/blocked_user.dart';
import 'package:parrokit/features/community/block/presentation/blocked_users_screen.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me', displayName: '앵무');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 차단·풀기 부름을 적어만 둔다.
class _Blocks extends ChangeNotifier implements BlockProvider {
  List<BlockedUser> list = [];
  final calls = <String>[];

  /// 다음 차단·풀기가 될지.
  bool succeed = true;
  String? error;

  /// 채워 두면 차단·풀기가 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  bool _loading = false;

  @override
  bool get loadFailed => false;

  @override
  List<BlockedUser> get blockedUsers => list;

  @override
  bool get isLoading => _loading;

  @override
  String? get errorMessage => error;

  @override
  Future<void> loadBlockedUsers() async => calls.add('load');

  Future<bool> _run(String call) async {
    calls.add(call);
    if (gate != null) {
      _loading = true;
      notifyListeners();
      await gate!.future;
      _loading = false;
      notifyListeners();
    }
    return succeed;
  }

  @override
  Future<bool> blockUserByDisplayName(String displayName) =>
      _run('block $displayName');

  @override
  Future<bool> blockUserByUid(String blockedUserId) =>
      _run('block uid $blockedUserId');

  @override
  Future<bool> unblockUser(String blockedUserId) =>
      _run('unblock $blockedUserId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 글 목록을 몇 번 읽었는지만 센다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  int reads = 0;

  /// 채워 두면 글 목록 읽기가 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    reads++;
    await gate?.future;
    return const PostPage(posts: [], lastDocument: null, hasMore: false);
  }
}

void main() {
  late _User user;
  late _Blocks blocks;
  late _Repo repo;
  late CommunityProvider community;

  setUp(() {
    user = _User();
    blocks = _Blocks();
    repo = _Repo();
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<BlockProvider>.value(value: blocks),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const BlockedUsersScreen(),
      ),
    ));
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> block(WidgetTester tester, String nickname) async {
    await tester.enterText(find.byType(TextField), nickname);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('block-submit')));
    await settle(tester);
  }

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  Iterable<String> writes() => blocks.calls.where((c) => c != 'load');

  group('열면', () {
    testWidgets('차단 목록을 한 번 읽고, 없으면 그렇게 알린다', (tester) async {
      await open(tester);

      expect(blocks.calls, ['load']);
      expect(find.text(blockedUsersTitle), findsOneWidget);
      expect(find.text('아직 차단한 사용자가 없어요.'), findsOneWidget);
      // 화면 이름과 칸 이름이 말하므로 안내 글과 '차단 목록' 머리는 없다(12-28).
      expect(find.text('차단 목록'), findsNothing);
      expect(find.textContaining('차단할 수 있어요'), findsNothing);
      expect(find.text('차단할 닉네임'), findsOneWidget);
      expect(find.text(unblockLabel), findsNothing);
    });

    testWidgets('차단한 사람마다 이름과 풀기 단추가 있다', (tester) async {
      blocks.list = const [
        BlockedUser(id: 'u1', displayName: '시끄러운새'),
        BlockedUser(id: 'u2'),
      ];
      await open(tester);

      expect(find.text('시끄러운새'), findsOneWidget);
      // 이름이 없는 사람도 빈 줄로 두지 않는다.
      expect(find.text(commentUnknownNickname), findsOneWidget);
      expect(find.widgetWithText(TextButton, unblockLabel), findsNWidgets(2));
      expect(find.text('아직 차단한 사용자가 없어요.'), findsNothing);
    });
  });

  group('닉네임으로 차단', () {
    testWidgets('빈칸을 걷은 닉네임으로 차단하고, 글 목록을 다시 읽고, 칸을 비우고 알린다', (tester) async {
      await open(tester);
      await block(tester, '  시끄러운새 ');

      expect(writes(), ['block 시끄러운새']);
      // 그 사람 글이 목록에서 빠지도록 다시 읽는다.
      expect(repo.reads, 1);
      expect(inputText(tester), isEmpty);
      expect(find.text(blockedMessage), findsOneWidget);
    });

    testWidgets('키보드의 완료로도 차단한다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '시끄러운새');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);

      expect(writes(), ['block 시끄러운새']);
      expect(find.text(blockedMessage), findsOneWidget);
    });

    testWidgets('빈 채로 키보드의 완료를 눌러도 나서지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);

      expect(writes(), isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('내 닉네임이면 차단하지 않고 그렇게 알린다', (tester) async {
      await open(tester);
      await block(tester, ' 앵무 ');

      expect(writes(), isEmpty);
      expect(find.text(blockSelfMessage), findsOneWidget);
      expect(repo.reads, 0);
    });

    testWidgets('내 닉네임이 없으면 그 검사는 건너뛴다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await block(tester, '앵무');
      expect(writes(), ['block 앵무']);
    });

    testWidgets('못 했으면 차단했다고 하지 않고 까닭을 알리며 적은 닉네임은 그대로 둔다', (tester) async {
      blocks
        ..succeed = false
        ..error = '그 닉네임을 쓰는 사람이 없어요.';
      await open(tester);
      await block(tester, '없는새');

      expect(find.text('그 닉네임을 쓰는 사람이 없어요.'), findsOneWidget);
      expect(find.text(blockedMessage), findsNothing);
      expect(inputText(tester), '없는새');
      expect(repo.reads, 0);
    });

    testWidgets('까닭을 못 받았으면 못 했다는 말을 쓴다', (tester) async {
      blocks.succeed = false;
      await open(tester);
      await block(tester, '없는새');

      expect(find.text(blockFailedMessage), findsOneWidget);
    });

    testWidgets('도는 동안에는 단추가 꺼져 한 번만 나간다', (tester) async {
      blocks.gate = Completer<void>();
      await open(tester);
      await tester.enterText(find.byType(TextField), '시끄러운새');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('block-submit')));
      await tester.pump();

      final button = tester
          .widget<FilledButton>(find.byKey(const ValueKey('block-submit')));
      expect(button.onPressed, isNull);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('block-submit')),
              matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('block-submit')),
          warnIfMissed: false);
      await tester.pump();
      expect(writes(), hasLength(1));

      blocks.gate!.complete();
      await settle(tester);
      expect(find.text(blockedMessage), findsOneWidget);
    });
  });

  group('차단 풀기', () {
    setUp(() => blocks.list = const [
          BlockedUser(id: 'u1', displayName: '시끄러운새'),
          BlockedUser(id: 'u2', displayName: '조용한새'),
        ]);

    testWidgets('누른 그 사람을 풀고, 글 목록을 다시 읽고 알린다', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).at(1));
      await settle(tester);

      expect(writes(), ['unblock u2']);
      // 그 사람 글이 다시 보이도록 읽는다.
      expect(repo.reads, 1);
      expect(find.text(unblockedMessage), findsOneWidget);
    });

    // 풀면 이름이 사라져, 잘못 눌렀을 때 누구였는지 알 길이 없었다.
    testWidgets('되돌리기를 누르면 그 사람을 다시 차단한다', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).at(1));
      await settle(tester);
      await tester.tap(find.text('되돌리기'));
      await settle(tester);
      await settle(tester);

      expect(writes(), ['unblock u2', 'block uid u2']);
      expect(repo.reads, 2);
      expect(find.text(undoneMessage), findsOneWidget);
    });

    testWidgets('다시 차단하지 못하면 되돌렸다고 하지 않는다', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).at(1));
      await settle(tester);
      blocks.succeed = false;
      await tester.tap(find.text('되돌리기'));
      await settle(tester);
      await settle(tester);

      expect(find.text(undoFailedMessage), findsOneWidget);
      expect(find.text(undoneMessage), findsNothing);
      expect(repo.reads, 1);
    });

    testWidgets('못 했으면 풀었다고 하지 않고 까닭을 알린다', (tester) async {
      blocks
        ..succeed = false
        ..error = '인터넷 연결을 확인해 주세요.';
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).first);
      await settle(tester);

      expect(find.text('인터넷 연결을 확인해 주세요.'), findsOneWidget);
      expect(find.text(unblockedMessage), findsNothing);
      expect(repo.reads, 0);
    });

    testWidgets('까닭을 못 받았으면 못 풀었다는 말을 쓴다', (tester) async {
      blocks.succeed = false;
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).first);
      await settle(tester);

      expect(find.text(unblockFailedMessage), findsOneWidget);
    });

    testWidgets('도는 동안에는 풀기 단추가 다 꺼진다', (tester) async {
      blocks.gate = Completer<void>();
      await open(tester);
      await tester.tap(find.widgetWithText(TextButton, unblockLabel).first);
      await tester.pump();

      for (final button in tester.widgetList<TextButton>(
          find.widgetWithText(TextButton, unblockLabel))) {
        expect(button.onPressed, isNull);
      }
      blocks.gate!.complete();
      await settle(tester);
      expect(writes(), ['unblock u1']);
    });
  });

  testWidgets('끝나기 전에 화면이 사라져도 넘어지지 않고 알리지도 않는다', (tester) async {
    blocks.gate = Completer<void>();
    await open(tester);
    await tester.enterText(find.byType(TextField), '시끄러운새');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('block-submit')));
    await tester.pump();

    await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: Text('다른 화면'))));
    blocks.gate!.complete();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(blockedMessage), findsNothing);
    expect(repo.reads, 0);
  });

  // 차단은 됐고 글 목록을 다시 읽는 중이다. 그 사이에 나가면 버린 입력 칸을
  // 비우려다 터진다.
  testWidgets('글 목록을 다시 읽는 사이에 화면이 사라져도 넘어지지 않는다', (tester) async {
    repo.gate = Completer<void>();
    await open(tester);
    await tester.enterText(find.byType(TextField), '시끄러운새');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('block-submit')));
    await tester.pump();
    expect(repo.reads, 1);

    await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: Text('다른 화면'))));
    repo.gate!.complete();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(blockedMessage), findsNothing);
  });

  testWidgets('풀고 글 목록을 다시 읽는 사이에 화면이 사라지면 알리지 않는다', (tester) async {
    blocks.list = const [BlockedUser(id: 'u1', displayName: '시끄러운새')];
    repo.gate = Completer<void>();
    await open(tester);
    await tester.tap(find.widgetWithText(TextButton, unblockLabel));
    await tester.pump();
    expect(repo.reads, 1);

    await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: Text('다른 화면'))));
    repo.gate!.complete();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(unblockedMessage), findsNothing);
  });
}
