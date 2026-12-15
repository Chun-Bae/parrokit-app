// 로그인·가입 화면 아래의 약관 동의 안내(2026-12-15, 출시 점검 A1).
//
// 가입하는 길이 다섯(이메일, 구글, 카카오, 네이버, 애플)인데 어느 길에도
// 약관을 보여 주는 곳이 없었다. 소셜 로그인은 단추 한 번에 계정이 생기므로
// 단추 바로 아래에 '누르면 동의한 것'이라고 적고 두 글을 열 수 있게 한다.
// 커뮤니티에 처음 글을 쓸 때는 따로 '커뮤니티 약속' 창에서 한 번 더 묻는다
// (community_write_gate.dart).
import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';

class LegalConsentNotice extends StatelessWidget {
  const LegalConsentNotice({super.key, required this.action});

  /// 무엇을 하면 동의한 것인지('로그인하면', '가입하면').
  final String action;

  @override
  Widget build(BuildContext context) {
    final base = context.texts.labelSmall
        .copyWith(color: context.tokens.textTertiary, height: 1.5);
    final link = base.copyWith(
      color: context.tokens.textSecondary,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: context.tokens.textTertiary,
    );

    Widget open(String title, String url) => Semantics(
          link: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => pushAppScreen(
              context,
              WebDocumentScreen(title: title, url: url),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(title, style: link),
            ),
          ),
        );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$action ', style: base),
        open('이용 약관', appTermsUrl),
        Text('과 ', style: base),
        open('개인정보 처리방침', appPrivacyUrl),
        Text('에 동의하게 돼요.', style: base),
      ],
    );
  }
}
