// ============================================================================
// lib/features/more/presentation/sections/info_section.dart
// ============================================================================
//
// [역할]
// 정보 섹션 위젯.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:parrokit/core/shared/widgets/tip_dialog.dart';

import '../widgets/nav_tile.dart';
import '../web_document_screen.dart';

/// 정보 섹션.
class InfoSection extends StatefulWidget {
  const InfoSection({super.key});

  @override
  State<InfoSection> createState() => _InfoSectionState();
}

class _InfoSectionState extends State<InfoSection> {
  String _versionLabel = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() => _versionLabel = '${info.version} (${info.buildNumber})');
    });
  }

  @override
  Widget build(BuildContext context) {
    // 카드 테두리·그림자·여백 없이 목록으로 붙인다.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 0),
      child: Column(
        children: [
          NavTile(
            icon: Icons.info_outline,
            title: '앱 정보',
            // 버전을 보여 주고, 누르면 오픈소스 라이선스를 연다. 앱 어디에도
            // 라이선스를 보는 곳이 없었다(Flutter·패키지·ffmpeg 고지, 안드로이드
            // 점검 140 — 결정 거리에서 권한 '앱 정보 줄을 누르면 열기'로 넣음).
            onTap: () => pushAppScreen(
              context,
              LicensePage(
                applicationName: '패로킷',
                applicationVersion: _versionLabel,
              ),
            ),
            // 눌리는 줄은 '저장 용량'처럼 글자 옆에 화살표를 둔다.
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _versionLabel,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.35),
                ),
              ],
            ),
          ),
          NavTile(
            icon: Icons.help_outline,
            // '도움말'이라는 이름에 견주면 내용이 안내 세 가지뿐이라, 사용법
            // 도움말을 기대하고 누르면 어긋났다. 창 제목과 같은 말로 둔다(5차).
            title: '이용 안내',
            onTap: () => showTipDialog(context, force: true),
          ),
          NavTile(
            // 앱 어디에도 물어볼 곳이 없었다. 정지된 계정 안내는 '문의해 주세요'라고
            // 하는데 문의할 길이 없었다(안드로이드 점검 12-23).
            icon: Icons.mail_outline_rounded,
            title: '자주 묻는 질문·문의',
            onTap: () {
              pushAppScreen(
                context,
                const WebDocumentScreen(
                  title: '자주 묻는 질문·문의',
                  url: appSupportUrl,
                ),
              );
            },
          ),
          NavTile(
            icon: Icons.privacy_tip_outlined,
            title: '개인정보 처리방침',
            onTap: () {
              pushAppScreen(
                context,
                const WebDocumentScreen(
                  title: '개인정보 처리방침',
                  url: appPrivacyUrl,
                ),
              );
            },
          ),
          NavTile(
            // 개인정보 처리방침과 같은 방패 아이콘이라 구분이 안 됐다(5차).
            icon: Icons.description_outlined,
            title: '이용 약관',
            onTap: () {
              pushAppScreen(
                context,
                const WebDocumentScreen(
                  title: '이용 약관',
                  url: appTermsUrl,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
