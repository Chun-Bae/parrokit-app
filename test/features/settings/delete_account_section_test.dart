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
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/delete_account_section.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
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
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;

  setUp(() => user = _User());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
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
    // 탈퇴해도 스토어 구독은 끝나지 않는다. 그걸 함께 알린다(애플 5.1.1(v)).
    expect(
        find.text('탈퇴하면 모든 데이터가 지워지고\n'
            '되돌릴 수 없어요.\n'
            '구독은 스토어에서 따로 해지해야 해요.\n'
            '정말 탈퇴할까요?'),
        findsOneWidget);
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

  // 탈퇴가 되면 앱이 로그인 화면으로 넘어가 이 단추가 사라진다. 사라진 화면의
  // context로 알리려다 넘어지면 안 된다.
  testWidgets('끝나기 전에 화면이 사라져도 넘어지지 않는다', (tester) async {
    user.hold = Completer<void>();
    await ask(tester);
    await answer(tester, '탈퇴');
    expect(user.deletes, 1);

    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: Text('로그인 화면')),
    ));
    user.hold!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('탈퇴했어요.'), findsNothing);
  });
}
