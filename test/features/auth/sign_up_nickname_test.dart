import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/sign-up/sign_up_screen.dart';

/// 회원가입 화면이 쓰는 것만 흉내 낸다.
class _FakeUserProvider extends ChangeNotifier implements UserProvider {
  bool available = true;
  bool fail = false;

  @override
  bool get isLoading => false;

  @override
  Future<bool> isNicknameAvailable(String nickname) async {
    if (fail) throw Exception('network');
    return available;
  }

  /// 확인을 지나면 가입으로 넘어간다. 여기서는 늘 실패하게 해 화면에 머문다.
  @override
  Future<void> signUpWithEmail({
    required String email,
    required String password,
    String? nickname,
    bool sendEmailVerification = true,
  }) async =>
      throw StateError('가입은 이 테스트가 보는 것이 아니다');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(UserProvider user) => ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: const MaterialApp(home: SignUpScreen()),
    );

Finder get _nicknameField => find.ancestor(
      of: find.text('닉네임'),
      matching: find.byType(TextFormField),
    );

/// 칸을 다 채우고 '회원가입'을 누른다. 닉네임은 이 단추가 확인한다 - 옆에 있던
/// '중복 확인' 단추는 뺐다(군더더기 덜기, 12-28).
Future<void> _submitWith(WidgetTester tester, String nickname) async {
  Finder field(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField));
  await tester.enterText(field('이메일'), 'me@x.com');
  await tester.enterText(_nicknameField, nickname);
  await tester.enterText(field('비밀번호'), 'secret1');
  await tester.enterText(field('비밀번호 확인'), 'secret1');
  await tester.pump();
  await tester.tap(find.widgetWithText(ElevatedButton, '회원가입'));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('닉네임 확인이 실패하면 왜 안 됐는지 화면에 뜬다', (tester) async {
    final user = _FakeUserProvider()..fail = true;

    await tester.pumpWidget(_app(user));
    await _submitWith(tester, '춘배');

    // 온보딩과 같은 문제였다. 실패 때 _hasCheckedNickname을 false로 돌려서
    // 안내가 조건에 걸려 안 보였다.
    expect(find.text('닉네임을 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요.'), findsOneWidget);
  });

  testWidgets('쓸 수 있는 닉네임과 이미 쓰는 닉네임을 구분해 알린다', (tester) async {
    final user = _FakeUserProvider();

    await tester.pumpWidget(_app(user));
    await _submitWith(tester, '춘배');
    expect(find.text('쓸 수 있는 이름이에요.'), findsOneWidget);

    user.available = false;
    await tester.enterText(_nicknameField, '다른이름');
    await tester.pump();
    expect(find.text('쓸 수 있는 이름이에요.'), findsNothing);
    await _submitWith(tester, '다른이름');
    expect(find.text('이미 누가 쓰고 있어요.'), findsOneWidget);
  });

  testWidgets('회원가입 닉네임도 프로필 수정과 같은 길이까지만 쳐진다', (tester) async {
    final user = _FakeUserProvider();

    await tester.pumpWidget(_app(user));
    final tooLong = '가' * (nicknameMaxLength + 5);
    await tester.enterText(_nicknameField, tooLong);
    await tester.pump();

    final field = tester.widget<TextFormField>(_nicknameField);
    expect(field.controller!.text.length, nicknameMaxLength);
  });
}
