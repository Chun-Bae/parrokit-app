// 회원탈퇴 단추(정리 잡 반복 351).
//
// `delete_account_section.dart`는 23줄 중 1줄만 돌았다. 앱에서 가장 되돌릴 수
// 없는 일이다 - 누르면 계정과 모든 데이터가 지워진다. 깨지면 조용하고 크다 -
// 취소했는데 탈퇴되거나, 창 밖을 눌러 닫았는데 탈퇴되거나, 못 했는데
// '탈퇴했어요'라고 한다.
//
// 실행: flutter test test/features/settings/delete_account_section_test.dart
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/delete_account_section.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_state.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Migration extends Fake implements ClipMigrationRepository {
  ({int device, int server}) count = (device: 0, server: 0);
  Object? countError;
  Object? forgetError;
  final forgot = <String>[];

  @override
  Future<({int device, int server})> countClipsBeforeLeaving() async =>
      countError == null ? count : throw countError!;

  @override
  Future<void> forgetAccountClips(String uid) async {
    forgot.add(uid);
    if (forgetError != null) throw forgetError!;
  }
}

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  final _Migration migrationService = _Migration();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Subscription extends ChangeNotifier implements SubscriptionProvider {
  @override
  SubscriptionState state = SubscriptionState.free;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? currentUser = const AppUser(id: 'u1', parrots: 0, crackers: 0);

  int deletes = 0;

  /// 탈퇴할 때 던질 것. null이면 탈퇴된다.
  Object? error;

  /// 탈퇴가 끝나는 때를 테스트가 정하고 싶을 때.
  Completer<void>? hold;

  @override
  Future<void> deleteAccount() async {
    deletes++;
    await hold?.future;
    if (error != null) throw error!;
    // 진짜도 끝나면 사람을 비운다. 그 뒤에 누구였는지 물으면 늦다.
    currentUser = null;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  late _Clips clips;
  late _Subscription subscription;

  setUp(() {
    user = _User();
    clips = _Clips();
    subscription = _Subscription();
    SharedPreferences.setMockInitialValues({
      'parrokit.my_words.v1.u1': '[]',
      'parrokit.my_words.v1.u2': '[]',
      'parrokit.auth.last_sign_in_way.v1': '카카오',
    });
  });

  Future<Set<String>> savedKeys() async =>
      (await SharedPreferences.getInstance()).getKeys();

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<SubscriptionProvider>.value(value: subscription),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: Center(child: DeleteAccountSection())),
      ),
    ));
  }

  /// 단추를 눌러 묻는 창을 띄운다.
  Future<void> ask(WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('회원탈퇴'));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(TextButton, label));
    await tester.pumpAndSettle();
  }

  testWidgets('누르면 되돌릴 수 없다고 묻기만 하고, 아직 탈퇴하지 않는다', (tester) async {
    await ask(tester);
    expect(
        find.text('문장·단어·학습 기록과\n'
            '커뮤니티 글·댓글이 지워지고\n'
            '되돌릴 수 없어요.'),
        findsOneWidget);
    expect(find.text('정말 탈퇴할까요?'), findsOneWidget);
    expect(find.widgetWithText(TextButton, '취소'), findsOneWidget);
    expect(find.widgetWithText(TextButton, '탈퇴'), findsOneWidget);
    expect(user.deletes, 0);
  });

  testWidgets('취소하면 탈퇴하지 않고 아무 말도 안 한다', (tester) async {
    await ask(tester);
    await answer(tester, '취소');

    expect(user.deletes, 0);
    expect(find.text('탈퇴했어요.'), findsNothing);
    expect(find.text('회원탈퇴'), findsOneWidget, reason: '묻는 창만 닫혔다');
  });

  // 창 밖을 눌러 닫는 것은 '안 한다'다.
  testWidgets('창 밖을 눌러 닫아도 탈퇴하지 않는다', (tester) async {
    await ask(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('정말 탈퇴할까요?'), findsNothing);
    expect(user.deletes, 0);
  });

  testWidgets('탈퇴를 누르면 한 번 탈퇴하고 알린다', (tester) async {
    await ask(tester);
    await answer(tester, '탈퇴');

    expect(user.deletes, 1);
    expect(find.text('탈퇴했어요.'), findsOneWidget);
  });

  group('탈퇴하지 못했을 때', () {
    testWidgets('탈퇴했다고 하지 않고, 서버의 영어 원문도 보여 주지 않는다', (tester) async {
      user.error = Exception('INTERNAL: deleteAccount failed at index.js:42');
      await ask(tester);
      await answer(tester, '탈퇴');

      expect(user.deletes, 1);
      expect(find.text('탈퇴했어요.'), findsNothing);
      expect(find.text('탈퇴하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
    });

    // 로그인한 지 오래되면 Firebase가 탈퇴를 막는다. 무엇을 하면 되는지 알린다.
    testWidgets('다시 로그인해야 하면 그렇게 알린다', (tester) async {
      user.error = FirebaseAuthException(code: 'requires-recent-login');
      await ask(tester);
      await answer(tester, '탈퇴');

      expect(find.text('보안을 위해 로그아웃 후 다시 로그인한 뒤 시도해 주세요.'), findsOneWidget);
      expect(find.text('탈퇴했어요.'), findsNothing);
    });
  });

  // 손님 눈 목록 34 '비2'(12-26). 무엇이 사라지고 무엇이 남는지 모른 채 누르면
  // 남은 패롯은 날리고, 폰에는 클립이 남아 다음 사람이 본다.
  group('무엇이 사라지고 무엇이 남는지 알린다', () {
    testWidgets('남은 패롯과 크래커', (tester) async {
      user.currentUser =
          const AppUser(id: 'u1', parrots: 1200, subParrots: 34, crackers: 760);
      await ask(tester);
      expect(find.text('남은 패롯 1,234개, 크래커 760개도\n사라져요.'), findsOneWidget);
    });

    testWidgets('남은 것이 없으면 그 말은 없다', (tester) async {
      await ask(tester);
      expect(find.textContaining('사라져요'), findsNothing);
      expect(find.textContaining('폰에 남아요'), findsNothing);
    });

    testWidgets('이 기기에만 있는 클립은 남는다', (tester) async {
      clips.migrationService.count = (device: 7, server: 0);
      await ask(tester);
      expect(find.textContaining('서버에서'), findsNothing);
      expect(find.text('이 기기에만 있는 클립 7개는\n폰에 남아요.'), findsOneWidget);
    });

    testWidgets('서버에 백업한 클립은 지워진다', (tester) async {
      clips.migrationService.count = (device: 0, server: 12);
      await ask(tester);
      expect(find.text('백업한 클립 12개도\n서버에서 지워져요.'), findsOneWidget);
      expect(find.textContaining('폰에 남아요'), findsNothing);
    });

    testWidgets('클립을 못 세도 창은 뜬다', (tester) async {
      clips.migrationService.countError = StateError('db');
      await ask(tester);
      expect(find.text('정말 탈퇴할까요?'), findsOneWidget);
    });
  });

  // 탈퇴해도 스토어 구독은 끝나지 않는다(애플 5.1.1(v)). 탈퇴한 뒤에는 앱에서
  // 구독 관리로 갈 수 없다.
  group('구독', () {
    final manage =
        find.byKey(const ValueKey('delete-account-manage-subscription'));

    testWidgets('구독 중이면 계속 결제된다고 알리고 관리로 갈 수 있다', (tester) async {
      subscription.state = const SubscriptionState(
          tier: SubscriptionTier.pro, status: SubscriptionStatus.active);
      await ask(tester);
      expect(find.text('구독은 탈퇴해도 계속 결제돼요.\n먼저 해지해 주세요.'), findsOneWidget);
      expect(manage, findsOneWidget);
    });

    testWidgets('이미 해지했으면 구독 말을 하지 않는다', (tester) async {
      subscription.state = const SubscriptionState(
          tier: SubscriptionTier.pro, status: SubscriptionStatus.canceled);
      await ask(tester);
      expect(find.textContaining('구독'), findsNothing);
    });

    // 구독 상태를 아직 못 받았을 수도 있어 말은 남긴다.
    testWidgets('구독 중인지 모르면 말만 한다', (tester) async {
      await ask(tester);
      expect(find.text('구독 중이면 스토어에서 따로\n해지해야 해요.'), findsOneWidget);
      expect(manage, findsNothing);
    });
  });

  group('이 폰에 남은 것', () {
    testWidgets('탈퇴하면 그 계정의 것만 지운다', (tester) async {
      await ask(tester);
      await answer(tester, '탈퇴');
      expect(clips.migrationService.forgot, ['u1']);
      expect(await savedKeys(), {'parrokit.my_words.v1.u2'});
    });

    testWidgets('탈퇴하지 못했으면 하나도 지우지 않는다', (tester) async {
      user.error = StateError('down');
      await ask(tester);
      await answer(tester, '탈퇴');
      expect(clips.migrationService.forgot, isEmpty);
      expect(await savedKeys(), hasLength(3));
    });

    testWidgets('폰에서 지우다 막혀도 탈퇴했다고 알린다', (tester) async {
      clips.migrationService.forgetError = StateError('disk');
      await ask(tester);
      await answer(tester, '탈퇴');
      expect(find.text('탈퇴했어요.'), findsOneWidget);
    });
  });

  // 서버가 다 지우는 데 길면 1분이 걸린다. 전에는 창이 바로 닫히고 아무 일도
  // 없어 보여 또 누르게 됐다.
  testWidgets('지우는 동안 기다리라고 하고, 닫거나 또 누를 수 없다', (tester) async {
    user.hold = Completer<void>();
    await ask(tester);
    await tester.tap(find.widgetWithText(TextButton, '탈퇴'));
    await tester.pump(const Duration(milliseconds: 300));

    final waiting = find.text('탈퇴하는 중이에요…');
    expect(waiting, findsOneWidget);
    expect(find.widgetWithText(TextButton, '탈퇴'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(waiting, findsOneWidget);

    user.hold!.complete();
    await tester.pumpAndSettle();
    expect(waiting, findsNothing);
    expect(user.deletes, 1);
    expect(find.text('탈퇴했어요.'), findsOneWidget);
  });

  // 탈퇴가 되면 앱이 로그인 화면으로 넘어가 이 단추가 사라진다. 사라진 화면의
  // context로 알리려다 넘어지면 안 된다.
  testWidgets('끝나기 전에 화면이 사라져도 넘어지지 않고, 로그인 화면에서 알린다', (tester) async {
    user.hold = Completer<void>();
    await ask(tester);
    await tester.tap(find.widgetWithText(TextButton, '탈퇴'));
    await tester.pump();
    expect(user.deletes, 1);

    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: Text('로그인 화면')),
    ));
    user.hold!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('로그인 화면'), findsOneWidget);
    expect(find.text('탈퇴했어요.'), findsOneWidget);
  });
}
