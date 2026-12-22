// 약관·개인정보 처리방침 화면(5차).
//
// 문서는 노션 공개 쪽을 웹뷰로 띄운다. 노션은 로그인하지 않은 사람에게
// 영어 가입 유도 띠를 문서 맨 위에 꽂는다 - 한국어 약관 위에 "You're almost
// there — sign up to start building in Notion today"가 붙고, 심사에서도
// 문서가 아니라 노션 가입 화면처럼 보인다. 시뮬레이터에서 눈으로 확인하고
// 가렸다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';

void main() {
  final screen = File(
    'lib/features/settings/more/presentation/web_document_screen.dart',
  ).readAsStringSync();

  test('문서를 띄우면 바깥에서 끼워 넣은 것을 가린다', () {
    final finished = screen.indexOf('onPageFinished');
    final hide = screen.indexOf('_hideHostChrome()');
    expect(finished, greaterThan(-1));
    expect(hide, greaterThan(-1), reason: '가리는 것을 부른다');
    expect(finished, lessThan(hide), reason: '다 그려진 뒤에 가린다');
  });

  test('가리는 대상에 가입 유도 띠와 제목줄이 들어 있다', () {
    expect(screen, contains('notion-topbar'));
    expect(screen, contains('sign up to start building'));
    expect(screen, contains('Sign up or login'));
    // 늦게 그려지는 것도 잡는다. 노션은 본문을 비동기로 그린다.
    expect(screen, contains('MutationObserver'));
  });

  test('못 가려도 문서는 보여 준다', () {
    // 클래스 이름은 노션이 언제든 바꾼다. 거기서 터지면 약관이 아예
    // 안 열리므로, 실패는 로그만 남기고 넘어간다.
    final body = screen.substring(screen.indexOf('_hideHostChrome()'));
    expect(body, contains('try {'));
    expect(body, contains('catch (error)'));
  });

  test('앱이 가리키는 문서가 현행 쪽이다', () {
    // 주소는 2026-12-15부터 legal_links.dart 한 곳에 둔다. 더보기는 그 이름을
    // 쓴다.
    final info = File(
      'lib/features/settings/more/presentation/sections/info_section.dart',
    ).readAsStringSync();
    final links = File('lib/core/shared/legal_links.dart').readAsStringSync();
    // 2025-11-20 옛 쪽에는 약관 자리에 개인정보처리방침이 한 번 더 들어
    // 있었고, 시행일도 비어 있었다(5차).
    expect(info.contains('2025-11-20'), isFalse,
        reason: '옛 문서를 가리키면 안 된다');
    expect(links.contains('2025-11-20'), isFalse,
        reason: '옛 문서를 가리키면 안 된다');
    expect(info, contains('appPrivacyUrl'));
    expect(info, contains('appTermsUrl'));
    // 2026-12-18부터 Notion 대신 지원 사이트의 현행판을 연다.
    expect(links, contains('https://parrokit-support.vercel.app/privacy')); // 방침
    expect(links, contains('https://parrokit-support.vercel.app/terms')); // 약관
    expect(links.contains('notion.so'), isFalse, reason: '옛 Notion 쪽을 가리키면 안 된다');
  });

  // 지원 사이트는 ?app=1이면 앱 제목줄과 겹치는 머리글·바닥글·판 목록을 숨긴다.
  // 안 붙여서 앱 안 약관에 사이트 메뉴와 '← 홈'이 떴다(안드로이드 점검 12-20).
  test('지원 사이트 문서는 app=1을 붙여 열고, 다른 주소는 그대로 연다', () {
    expect(webDocumentUri(appTermsUrl).toString(),
        'https://parrokit-support.vercel.app/terms?app=1');
    expect(webDocumentUri(appPrivacyUrl).queryParameters['app'], '1');
    expect(webDocumentUri('https://parrokit-support.vercel.app/terms?v=2')
        .queryParameters, {'v': '2', 'app': '1'});
    expect(webDocumentUri('https://example.com/a').toString(),
        'https://example.com/a');
  });

  // 방침의 연락 이메일을 누르면 안드로이드 웹뷰가 앱 안에 'ERR_UNKNOWN_URL_SCHEME'
  // 오류 화면을 띄웠다(12-20). 메일·전화 같은 주소는 앱 밖으로 넘기고, 웹 주소는 단어
  // 웹 검색처럼 다른 사이트라도 안에서 연다.
  test('메일·전화·intent 주소만 앱 밖으로 넘긴다', () {
    bool outside(String url) => webDocumentOpensOutside(Uri.parse(url));
    expect(outside('mailto:help@example.com?subject=x'), isTrue);
    expect(outside('tel:118'), isTrue);
    expect(outside('intent://dict#Intent;scheme=naver;end'), isTrue);
    expect(outside('https://parrokit-support.vercel.app/privacy?app=1'), isFalse);
    expect(outside('https://www.kopico.go.kr'), isFalse);
    expect(outside('about:blank'), isFalse);
  });
}

