import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/auth/legal_consent_notice.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';

void main() {
  testWidgets('무엇을 하면 동의한 것인지와 두 글 이름을 보여 준다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: LegalConsentNotice(action: '로그인하면')),
    ));
    expect(find.text('로그인하면 '), findsOneWidget);
    expect(find.text('이용 약관'), findsOneWidget);
    expect(find.text('개인정보 처리방침'), findsOneWidget);
    expect(find.text('에 동의하게 돼요.'), findsOneWidget);
  });

  test('로그인·가입 화면 둘 다 안내를 단다(가입하는 길 다섯이 모두 이 두 화면을 지난다)', () {
    for (final path in [
      'lib/features/auth/sign-in/sign_in_screen.dart',
      'lib/features/auth/sign-up/sign_up_screen.dart',
    ]) {
      expect(File(path).readAsStringSync(), contains('LegalConsentNotice('),
          reason: path);
    }
  });

  test('커뮤니티 약속 창도 같은 약관을 연다', () {
    expect(communityTermsUrl, appTermsUrl);
  });
}
