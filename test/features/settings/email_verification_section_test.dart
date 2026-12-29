// 더보기의 이메일 인증 한 줄(안드로이드 점검 2026-12-20, 군더더기 덜기 12-29).
//
// 360dp 폭(삼성 기본)·글꼴 1.3배에서 '인증 메일 재전송'이 두 줄로 넘어가며
// '재전 / 송'처럼 낱말 가운데가 끊긴 적이 있다. 단추는 한 줄로 두고, 긴 주소는
// 두 줄까지 보인다.
//
// 실행: flutter test test/features/settings/email_verification_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/settings/more/presentation/sections/email_verification_section.dart';

void main() {
  testWidgets('좁은 화면·큰 글꼴에서도 단추 이름은 한 줄이고 주소가 보인다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: EmailVerificationSection(
            email: 'someone.with.a.very.long.address@example.com',
            isLoading: false,
            onResendEmail: () {},
          ),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    // 한 줄이면 글 높이가 줄 하나 높이를 넘지 않는다.
    expect(tester.getSize(find.text('인증 메일 재전송')).height, lessThan(40));
    final email = find.text('someone.with.a.very.long.address@example.com');
    expect(tester.getSize(email).width, greaterThan(100));
  });
}
