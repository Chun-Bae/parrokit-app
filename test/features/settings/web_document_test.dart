// 약관·개인정보 처리방침 화면(5차).
//
// 문서는 노션 공개 쪽을 웹뷰로 띄운다. 노션은 로그인하지 않은 사람에게
// 영어 가입 유도 띠를 문서 맨 위에 꽂는다 - 한국어 약관 위에 "You're almost
// there — sign up to start building in Notion today"가 붙고, 심사에서도
// 문서가 아니라 노션 가입 화면처럼 보인다. 시뮬레이터에서 눈으로 확인하고
// 가렸다.

import 'dart:io';

import 'package:flutter/material.dart';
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
    expect(info.contains('2025-11-20'), isFalse, reason: '옛 문서를 가리키면 안 된다');
    expect(links.contains('2025-11-20'), isFalse, reason: '옛 문서를 가리키면 안 된다');
    expect(info, contains('appPrivacyUrl'));
    expect(info, contains('appTermsUrl'));
    // 2026-12-18부터 Notion 대신 지원 사이트의 현행판을 연다.
    expect(
        links, contains('https://parrokit-support.vercel.app/privacy')); // 방침
    expect(links, contains('https://parrokit-support.vercel.app/terms')); // 약관
    expect(links.contains('notion.so'), isFalse,
        reason: '옛 Notion 쪽을 가리키면 안 된다');
  });

  // 지원 사이트는 ?app=1이면 앱 제목줄과 겹치는 머리글·바닥글·판 목록을 숨긴다.
  // 안 붙여서 앱 안 약관에 사이트 메뉴와 '← 홈'이 떴다(안드로이드 점검 12-20).
  test('지원 사이트 문서는 app=1을 붙여 열고, 다른 주소는 그대로 연다', () {
    expect(webDocumentUri(appTermsUrl).toString(),
        'https://parrokit-support.vercel.app/terms?app=1');
    expect(webDocumentUri(appPrivacyUrl).queryParameters['app'], '1');
    expect(
        webDocumentUri('https://parrokit-support.vercel.app/terms?v=2')
            .queryParameters,
        {'v': '2', 'app': '1'});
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
    expect(
        outside('https://parrokit-support.vercel.app/privacy?app=1'), isFalse);
    expect(outside('https://www.kopico.go.kr'), isFalse);
    expect(outside('about:blank'), isFalse);
  });

  // 자주 묻는 질문에서 '도움말'로 넘어간 뒤 뒤로를 누르면 앞쪽이 아니라 더보기로
  // 나가 버렸다(손님 눈 목록 7 '오', 12-24 에뮬레이터).
  group('뒤로 단추', () {
    Future<List<String>> back(
        {required bool hasPrevious, bool broken = false}) async {
      final did = <String>[];
      await webDocumentBack(
        canGoBack: () async => broken ? throw StateError('x') : hasPrevious,
        goBack: () async => did.add('앞쪽으로'),
        close: () => did.add('닫기'),
      );
      return did;
    }

    test('웹 안에서 넘겨 온 쪽이 있으면 화면을 닫지 않고 앞쪽으로 간다', () async {
      expect(await back(hasPrevious: true), ['앞쪽으로']);
    });

    test('앞쪽이 없으면 화면을 닫는다', () async {
      expect(await back(hasPrevious: false), ['닫기']);
    });

    test('웹뷰가 답하지 못해도 갇히지 않고 닫힌다', () async {
      expect(await back(hasPrevious: true, broken: true), ['닫기']);
      final did = <String>[];
      await webDocumentBack(
        canGoBack: () async => true,
        goBack: () async => throw StateError('x'),
        close: () => did.add('닫기'),
      );
      expect(did, ['닫기']);
    });

    test('화면이 뒤로를 가로채고, 주소만 바뀌어도 돌아갈 곳을 다시 본다', () {
      expect(screen, contains('PopScope('));
      expect(screen, contains('canPop: !interceptBack'));
      // 아이폰에는 뒤로 단추가 없다. 가로채면 밀어서 닫기만 막힌다.
      expect(screen, contains('TargetPlatform.android && _canGoBack'));
      expect(screen, contains('webDocumentBack('));
      // 지원 사이트는 쪽을 새로 받지 않고 주소만 바꾼다.
      expect(screen, contains('onUrlChange:'));
    });
  });

  // 다음 사전은 검색 주소를 낱말 쪽으로 넘겨 준다. 뒤로 가면 다시 그 쪽으로
  // 돌아와 화면에서 나갈 수 없었다(손님 눈 목록 8 '두', 12-24 에뮬레이터).
  group('뒤로 가기를 되돌려 보내는 사이트', () {
    final t0 = DateTime(2026, 12, 24, 9);
    DateTime after(int ms) => t0.add(Duration(milliseconds: ms));

    test('뒤로 간 직후에 다른 쪽으로 넘겨 보내면 다음 뒤로는 닫는다', () {
      final trap = WebBackTrap();
      trap.wentBack(t0);
      trap.urlChanged('https://dic.example/search?q=word', after(300));
      // 같은 주소로 두 번 불려도(주소 바뀜·다 그림) 하나로 센다.
      trap.urlChanged('https://dic.example/search?q=word', after(350));
      expect(trap.bounced, isFalse);
      trap.urlChanged('https://dic.example/word', after(900));
      expect(trap.bounced, isTrue);
    });

    test('넘겨 보내는 주소가 매번 달라도 잡는다', () {
      final trap = WebBackTrap();
      trap.wentBack(t0);
      trap.urlChanged('https://search.example/search?q=a', after(200));
      trap.urlChanged('https://search.example/sorry?t=123', after(700));
      expect(trap.bounced, isTrue);
    });

    test('앞쪽으로 잘 돌아갔으면 닫지 않는다', () {
      final trap = WebBackTrap();
      trap.wentBack(t0);
      trap.urlChanged('https://dic.example/results', after(400));
      trap.urlChanged('https://dic.example/results', after(600));
      expect(trap.bounced, isFalse);
    });

    test('한참 뒤에 다른 쪽을 연 것은 사람이 누른 것이다', () {
      final trap = WebBackTrap();
      trap.wentBack(t0);
      trap.urlChanged('https://dic.example/results', after(400));
      trap.urlChanged('https://dic.example/word', after(8000));
      expect(trap.bounced, isFalse);
      // 그 뒤로는 세지 않는다.
      trap.urlChanged('https://dic.example/other', after(8100));
      expect(trap.bounced, isFalse);
    });

    test('뒤로 간 적이 없으면 아무 일도 없다', () {
      final trap = WebBackTrap();
      trap.urlChanged('https://dic.example/word', t0);
      trap.urlChanged('https://dic.example/other', after(100));
      expect(trap.bounced, isFalse);
    });

    test('위 단추는 언제나 화면을 닫는다', () {
      expect(screen, contains("ValueKey('web-document-close')"));
      expect(screen, contains('onClose: _close'));
      // 되돌아온 것을 알아챈 뒤의 뒤로도 닫는다.
      expect(screen, contains('if (_backTrap.bounced)'));
    });
  });

  // 아이폰에는 뒤로 단추가 없다. 자주 묻는 질문에서 '도움말'로 넘어가면 돌아갈
  // 길이 없었다 — 닫기도, 왼쪽 끝에서 미는 것도 화면을 통째로 닫았다(손님 눈
  // 목록 13 '니', 12-24 아이폰 시뮬레이터).
  group("아이폰의 '이전 페이지' 단추", () {
    bool shows(TargetPlatform platform,
            {bool canGoBack = true, bool bounced = false}) =>
        webDocumentShowsBackButton(
            platform: platform, canGoBack: canGoBack, bounced: bounced);

    test('아이폰에서 돌아갈 앞쪽이 있을 때만 보인다', () {
      expect(shows(TargetPlatform.iOS), isTrue);
      expect(shows(TargetPlatform.iOS, canGoBack: false), isFalse);
    });

    test('안드로이드는 뒤로 단추가 그 일을 하므로 두지 않는다', () {
      expect(shows(TargetPlatform.android), isFalse);
    });

    test('사이트가 뒤로 가기를 되돌려 보내면 숨긴다', () {
      expect(shows(TargetPlatform.iOS, bounced: true), isFalse);
    });

    Future<List<String>> open(WidgetTester tester, {required bool back}) async {
      final did = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            leadingWidth: WebDocumentLeading.widthFor(showsBack: back),
            leading: WebDocumentLeading(
              onClose: () => did.add('닫기'),
              onBack: back ? () => did.add('이전 페이지') : null,
            ),
            title: const Text('자주 묻는 질문·문의'),
          ),
        ),
      ));
      return did;
    }

    testWidgets('닫기 옆에 붙고, 누르면 닫지 않고 앞쪽으로 간다', (tester) async {
      final did = await open(tester, back: true);
      expect(tester.takeException(), isNull);
      final close =
          tester.getRect(find.byKey(const ValueKey('web-document-close')));
      final back =
          tester.getRect(find.byKey(const ValueKey('web-document-back')));
      expect(back.left, greaterThanOrEqualTo(close.right));
      expect(back.right,
          lessThanOrEqualTo(WebDocumentLeading.widthFor(showsBack: true)));
      expect(find.byTooltip('이전 페이지'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('web-document-back')));
      expect(did, ['이전 페이지']);
      await tester.tap(find.byKey(const ValueKey('web-document-close')));
      expect(did, ['이전 페이지', '닫기']);
    });

    testWidgets('앞쪽이 없으면 닫기만 있고, 닫기는 제자리다', (tester) async {
      await open(tester, back: true);
      final withBack =
          tester.getRect(find.byKey(const ValueKey('web-document-close')));
      await open(tester, back: false);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('web-document-back')), findsNothing);
      expect(tester.getRect(find.byKey(const ValueKey('web-document-close'))),
          withBack);
    });

    test('화면이 그 단추를 위 줄에 건다', () {
      expect(screen, contains('webDocumentShowsBackButton('));
      expect(screen,
          contains('WebDocumentLeading.widthFor(showsBack: showsBack)'));
      expect(screen, contains('bounced != _bounced'));
    });
  });
}
