// ============================================================================
// lib/features/more/presentation/web_document_screen.dart
// ============================================================================
//
// [역할]
// 웹뷰 문서 표시 화면 (개인정보처리방침, 이용약관 등).
//
// [레이어]
// Presentation Layer - View
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 앱 안 웹뷰로 열 주소. 지원 사이트면 `app=1`을 붙인다 — 사이트가 앱 제목줄과
/// 겹치는 자기 머리글(메뉴)·바닥글·판 목록을 숨긴다(사이트 layout.tsx). 안 붙여서
/// 앱 안 약관에 사이트 메뉴와 '← 홈'이 떠, 앱 안에서 사이트를 돌아다닐 수 있었다
/// (안드로이드 점검 12-20).
Uri webDocumentUri(String url) {
  final uri = Uri.parse(url);
  if (uri.host != 'parrokit-support.vercel.app') return uri;
  return uri.replace(queryParameters: {...uri.queryParameters, 'app': '1'});
}

/// 웹뷰 안에서 열지 않고 앱 밖으로 넘길 주소인지. http(s) 문서와 웹뷰가 스스로 다루는
/// 주소(about·data·blob·javascript)만 안에서 연다 — 단어 웹 검색은 다른 사이트로
/// 넘어가야 하므로 사이트로는 가르지 않는다.
bool webDocumentOpensOutside(Uri uri) => !const {
      'http',
      'https',
      'about',
      'data',
      'blob',
      'javascript',
    }.contains(uri.scheme.toLowerCase());

/// 뒤로를 눌렀을 때 할 일. 웹 안에서 넘겨 온 쪽이 있으면 그 앞쪽으로 돌아가고,
/// 없으면 화면을 닫는다.
///
/// 전에는 언제나 화면을 닫았다. 자주 묻는 질문에서 '도움말'로 넘어가 글을 읽다가
/// 뒤로를 누르면 앞쪽이 아니라 더보기로 나가 버려, 보던 자리를 잃었다(손님 눈
/// 목록 7 '오', 12-24 에뮬레이터). 사전(단어 웹 검색)도 같은 화면이라 결과에서
/// 낱말을 눌렀다가 뒤로 가면 검색이 통째로 닫혔다.
Future<void> webDocumentBack({
  required Future<bool> Function() canGoBack,
  required Future<void> Function() goBack,
  required VoidCallback close,
}) async {
  var hasPrevious = false;
  try {
    hasPrevious = await canGoBack();
  } catch (_) {/* 웹뷰가 답하지 못하면 닫는다. */}
  if (hasPrevious) {
    try {
      await goBack();
      return;
    } catch (_) {/* 못 돌아가면 닫는다. */}
  }
  close();
}

/// 뒤로 갔는데 사이트가 곧바로 다른 쪽으로 넘겨 보내는지 본다.
///
/// 다음 사전은 검색 주소를 낱말 쪽 주소로 넘겨 준다. 뒤로 가면 검색 주소로
/// 갔다가 다시 낱말 쪽으로 넘어와, 뒤로를 몇 번 눌러도 화면에서 나갈 수 없었다
/// (손님 눈 목록 8 '두', 12-24 에뮬레이터 — 웹 안에서 뒤로 가게 고친 뒤 생긴
/// 일). 구글은 넘겨 보내는 주소가 매번 달라서, 보던 주소와 같은지로는 못 잡는다.
/// 그래서 **뒤로 간 직후에 주소가 두 번 넘게 바뀌면**(뒤로 간 곳, 그리고 넘겨
/// 보낸 곳) 넘겨 보낸 것으로 보고 다음 뒤로는 화면을 닫는다.
class WebBackTrap {
  WebBackTrap({this.window = const Duration(seconds: 3)});

  /// 뒤로 간 뒤 이 시간 안에 일어난 주소 바뀜만 센다. 그 뒤는 사람이 누른 것이다.
  final Duration window;

  DateTime? _wentBackAt;
  final Set<String> _seen = {};
  bool _bounced = false;

  /// 방금 뒤로 간 것을 사이트가 넘겨 보냈다. 다음 뒤로는 화면을 닫아야 한다.
  bool get bounced => _bounced;

  /// 방금 뒤로 갔다.
  void wentBack(DateTime at) {
    _wentBackAt = at;
    _seen.clear();
    _bounced = false;
  }

  /// 보는 주소가 [url]로 바뀌었다(같은 주소로 여러 번 불려도 된다).
  void urlChanged(String? url, DateTime at) {
    final wentBackAt = _wentBackAt;
    if (wentBackAt == null || url == null) return;
    if (at.difference(wentBackAt) > window) {
      // 한참 뒤에 바뀐 것은 사람이 누른 것이다. 더 세지 않는다.
      _wentBackAt = null;
      _seen.clear();
      _bounced = false;
      return;
    }
    _seen.add(url);
    if (_seen.length >= 2) _bounced = true;
  }
}

/// 위 줄에 '이전 페이지' 단추를 둘지.
///
/// 안드로이드는 뒤로 단추가 웹 안의 앞쪽으로 데려다준다. 아이폰에는 그 단추가
/// 없어서, 자주 묻는 질문에서 '도움말'로 넘어가면 돌아갈 길이 없었다 — 닫기도,
/// 왼쪽 끝에서 미는 것도 화면을 통째로 닫았다(손님 눈 목록 13 '니', 12-24
/// 아이폰 시뮬레이터). 그래서 안드로이드가 아니면 돌아갈 앞쪽이 있을 때 닫기
/// 옆에 단추를 둔다. 사이트가 뒤로 가기를 되돌려 보내는 것을 알아챘으면
/// 숨긴다 — 눌러도 제자리라서다.
bool webDocumentShowsBackButton({
  required TargetPlatform platform,
  required bool canGoBack,
  required bool bounced,
}) =>
    platform != TargetPlatform.android && canGoBack && !bounced;

/// 웹 문서 화면 위 줄의 왼쪽 단추들: 닫기, 그리고 [onBack]이 있으면 '이전 페이지'.
class WebDocumentLeading extends StatelessWidget {
  const WebDocumentLeading({super.key, required this.onClose, this.onBack});

  /// 언제나 화면을 닫는다. 웹 안에서 어디에 있든, 사이트가 뒤로 가기를 되돌려
  /// 보내든 나갈 길이 하나는 있어야 한다.
  final VoidCallback onClose;

  /// 웹 안의 앞쪽으로 간다. 없으면 단추를 그리지 않는다.
  final VoidCallback? onBack;

  /// 단추 수에 맞는 너비. `AppBar.leadingWidth`에 넘긴다.
  static double widthFor({required bool showsBack}) => showsBack ? 104 : 56;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 4),
        IconButton(
          key: const ValueKey('web-document-close'),
          tooltip: '닫기',
          icon: const Icon(Icons.close_rounded),
          onPressed: onClose,
        ),
        if (onBack != null)
          IconButton(
            key: const ValueKey('web-document-back'),
            tooltip: '이전 페이지',
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: onBack,
          ),
      ],
    );
  }
}

/// 웹 문서 표시 화면.
class WebDocumentScreen extends StatefulWidget {
  const WebDocumentScreen({
    super.key,
    required this.title,
    required this.url,
  });

  final String title;
  final String url;

  @override
  State<WebDocumentScreen> createState() => _WebDocumentScreenState();
}

class _WebDocumentScreenState extends State<WebDocumentScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;

  /// 웹 안에서 돌아갈 앞쪽이 있는지. 있으면 뒤로가 화면을 닫지 않고 그리로 간다.
  bool _canGoBack = false;

  /// 사이트가 방금 뒤로 가기를 되돌려 보냈는지([WebBackTrap.bounced]를 화면에 비춘 것).
  bool _bounced = false;

  final _backTrap = WebBackTrap();

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  /// 안드로이드 뒤로 단추, 그리고 아이폰의 '이전 페이지' 단추. 웹 안에 앞쪽이
  /// 있으면 그리로, 없으면 화면을 닫는다.
  Future<void> _onSystemBack() async {
    if (_backTrap.bounced) {
      _close();
      return;
    }
    _backTrap.wentBack(DateTime.now());
    await webDocumentBack(
      canGoBack: _controller.canGoBack,
      goBack: _controller.goBack,
      close: _close,
    );
    unawaited(_refreshCanGoBack());
  }

  Future<void> _refreshCanGoBack() async {
    try {
      final value = await _controller.canGoBack();
      final bounced = _backTrap.bounced;
      if (mounted && (value != _canGoBack || bounced != _bounced)) {
        setState(() {
          _canGoBack = value;
          _bounced = bounced;
        });
      }
    } catch (_) {/* 모르면 그대로 둔다. */}
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(
        NavigationDelegate(
          // 메일·전화 같은 주소는 웹뷰가 못 연다. 안드로이드는 앱 안에 영어 오류 화면
          // ('Webpage not available … ERR_UNKNOWN_URL_SCHEME')을 띄웠고(방침의 연락
          // 이메일, 점검 12-20) 아이폰은 아무 일도 없었다. 앱 밖(메일 앱 등)으로 넘긴다.
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || !webDocumentOpensOutside(uri)) {
              return NavigationDecision.navigate;
            }
            unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)
                .catchError((Object _) => false));
            return NavigationDecision.prevent;
          },
          onPageFinished: (url) async {
            _backTrap.urlChanged(url, DateTime.now());
            await _hideHostChrome();
            if (mounted) {
              setState(() => _isLoading = false);
            }
            unawaited(_refreshCanGoBack());
          },
          // 지원 사이트는 쪽을 새로 받지 않고 주소만 바꾼다. 그때도 돌아갈 곳이
          // 생긴다.
          onUrlChange: (change) {
            _backTrap.urlChanged(change.url, DateTime.now());
            unawaited(_refreshCanGoBack());
          },
        ),
      )
      ..loadRequest(webDocumentUri(widget.url));
  }

  /// 문서를 띄워 주는 쪽이 끼워 넣는 것들을 가린다(5차).
  ///
  /// 약관과 개인정보 처리방침은 노션 공개 쪽을 그대로 띄운다. 그런데 노션은
  /// 로그인하지 않은 사람에게 **영어 가입 유도 띠**를 문서 맨 위에 꽂는다
  /// ("You're almost there — sign up to start building in Notion today").
  /// 한국어 약관 위에 영어 광고가 붙고, 심사에서도 문서가 아니라 노션
  /// 가입 화면처럼 보인다. 위쪽 제목줄과 햄버거 메뉴도 문서에는 필요 없다.
  ///
  /// 클래스 이름은 노션이 언제든 바꾸므로 거기에만 기대지 않는다. 글로도
  /// 한 번 더 찾고, 늦게 그려지는 것까지 잡게 지켜본다. 못 가려도 문서
  /// 자체는 그대로 보이므로 실패해도 넘어간다.
  Future<void> _hideHostChrome() async {
    try {
      await _controller.runJavaScript(r"""
(function () {
  var style = document.createElement('style');
  style.textContent = '.notion-topbar,.notion-topbar-mobile{display:none!important}';
  (document.head || document.documentElement).appendChild(style);

  function hideCta() {
    var nodes = document.querySelectorAll('div,section,aside');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var text = (el.innerText || '').trim();
      if (text.length === 0 || text.length > 160) continue;
      if (text.indexOf('sign up to start building') >= 0 ||
          text.indexOf('Sign up or login') >= 0 ||
          text.indexOf('Try Notion') >= 0 ||
          text.indexOf('Duplicate') === 0) {
        el.style.display = 'none';
      }
    }
  }

  hideCta();
  if (document.body) {
    new MutationObserver(hideCta)
        .observe(document.body, {childList: true, subtree: true});
  }
})();
""");
    } catch (error) {
      AppLogger.w('[WebDocument] 바깥 요소 가리기 실패(넘어간다): $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // 뒤로 단추를 가로채는 것은 안드로이드뿐이다. 아이폰에는 뒤로 단추가 없고,
    // 가로채면 밀어서 닫기만 막힌다.
    final interceptBack =
        defaultTargetPlatform == TargetPlatform.android && _canGoBack;
    final showsBack = webDocumentShowsBackButton(
      platform: defaultTargetPlatform,
      canGoBack: _canGoBack,
      bounced: _bounced,
    );
    return PopScope(
      canPop: !interceptBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_onSystemBack());
      },
      child: Scaffold(
        appBar: AppBar(
          // 닫기는 언제나 화면을 닫는다. 아이폰에서는 웹 안에 돌아갈 앞쪽이
          // 있을 때 그 옆에 '이전 페이지'가 붙는다.
          leadingWidth: WebDocumentLeading.widthFor(showsBack: showsBack),
          leading: WebDocumentLeading(
            onClose: _close,
            onBack: showsBack ? () => unawaited(_onSystemBack()) : null,
          ),
          title: Text(widget.title),
        ),
        // 웹 페이지는 아래 시스템 줄(세 단추 48dp·홈 막대 34pt)을 모른다. 그 밑에
        // 깔린 페이지 끝(바닥 글·사전의 고정 단추)은 끝까지 내려도 가린 채였다
        // (안드로이드 점검 174).
        body: SafeArea(
          top: false,
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_isLoading)
                LinearProgressIndicator(
                  minHeight: 2,
                  color: cs.primary,
                  backgroundColor: cs.surfaceContainerHighest,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
