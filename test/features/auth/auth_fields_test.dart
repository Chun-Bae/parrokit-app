// 로그인·가입·비밀번호 찾기가 함께 쓰는 칸과 이메일 오타 알아보기
// (손님 눈 목록 33 '기2', 12-26).
//
// 실행: flutter test test/features/auth/auth_fields_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/auth/auth_fields.dart';
import 'package:parrokit/features/auth/email_typo.dart';

void main() {
  group('이메일 뒷자리 오타', () {
    test('한 글자 틀리거나 빠뜨리거나 바꿔 친 것을 고친다', () {
      for (final (typed, fixed) in [
        ('me@gmial.com', 'gmail.com'),
        ('me@gmail.con', 'gmail.com'),
        ('me@gmail.co', 'gmail.com'),
        ('me@gmaill.com', 'gmail.com'),
        ('me@naver.cm', 'naver.com'),
        ('me@navercom', 'naver.com'),
        ('me@Nvaer.com ', 'naver.com'),
        ('me@hanmail.com', 'hanmail.net'),
        ('me@daum.com', 'daum.net'),
        ('me@icoud.com', 'icloud.com'),
      ]) {
        expect(emailDomainFix(typed), fixed, reason: typed);
      }
    });

    test('맞거나 모르는 뒷자리는 건드리지 않는다', () {
      for (final typed in [
        'me@gmail.com',
        'me@GMAIL.com',
        'me@mail.com',
        'me@ymail.com',
        'me@mycompany.co.kr',
        'me@example.com',
        'me',
        'me@',
        '@gmial.com',
        'a@b@gmial.com',
        '',
      ]) {
        expect(emailDomainFix(typed), isNull, reason: typed);
      }
    });

    test('치는 중에는 끝까지 칠 때까지 기다린다', () {
      for (final typed in ['me@gmail.co', 'me@gmail.', 'me@naver.co']) {
        expect(emailDomainFix(typed, typing: true), isNull, reason: typed);
      }
      expect(emailDomainFix('me@gmial.com', typing: true), 'gmail.com');
    });

    test('앞자리는 그대로 둔다', () {
      expect(withEmailDomain(' Me.Kim@gmial.com ', 'gmail.com'),
          'Me.Kim@gmail.com');
    });
  });

  Future<void> pump(WidgetTester tester, Widget field) =>
      tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: Form(child: AutofillGroup(child: field)))));

  testWidgets('단추를 누르면 뒷자리만 바뀌고 단추가 사라진다', (tester) async {
    final email = TextEditingController();
    addTearDown(email.dispose);
    await pump(
        tester, AuthEmailField(controller: email, validator: (_) => null));
    expect(find.byType(OutlinedButton), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'me@gmial.com');
    await tester.pump();
    await tester.tap(find.text('gmail.com으로 바꾸기'));
    await tester.pump();
    expect(email.text, 'me@gmail.com');
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('비밀번호는 가려 두고, 눈 단추로 보고 다시 가린다', (tester) async {
    final password = TextEditingController(text: 'secret1');
    addTearDown(password.dispose);
    await pump(
        tester,
        AuthPasswordField(
            controller: password,
            autofillHints: const [AutofillHints.password],
            validator: (_) => null));
    bool hidden() =>
        tester.widget<EditableText>(find.byType(EditableText)).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('비밀번호 보기'));
    await tester.pump();
    expect(hidden(), isFalse);
    await tester.tap(find.byTooltip('비밀번호 숨기기'));
    await tester.pump();
    expect(hidden(), isTrue);
  });

  // 이것이 없으면 폰의 비밀번호 저장이 뜨지 않아, 저장해 둔 사람도 외워야 했다.
  testWidgets('폰의 비밀번호 저장이 알아보는 이름을 단다', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await pump(
        tester,
        Column(children: [
          AuthEmailField(controller: text, validator: (_) => null),
          AuthPasswordField(
              controller: text,
              autofillHints: const [AutofillHints.password],
              validator: (_) => null),
        ]));
    final hints = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map((e) => e.autofillHints?.toList())
        .toList();
    expect(hints, [
      [AutofillHints.username, AutofillHints.email],
      [AutofillHints.password],
    ]);
  });
}
