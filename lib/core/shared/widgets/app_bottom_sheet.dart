import 'dart:async';

// 앱에서 쓰는 바텀시트 하나로 모은 것.
//
// 전에는 화면마다 showModalBottomSheet를 직접 불러서 모양이 조금씩 달랐다.
// 어떤 시트는 뒤에 어두운 막이 있고 어떤 시트는 없었고, 아래 탭 바와 겹쳐서
// 마지막 줄이 탭 바에 가렸다(5차, 사용자 의견).
//
// 여기서 한 번에 정한다:
// - 뒤에 어두운 막을 두지 않는다. 대신 테두리와 그림자로 떠 있는 것을 보인다.
// - 아래 탭 바 위에 뜬다. 탭 바가 없는 화면에서는 안전 영역만 띄운다.
// - 손잡이, 모서리, 최대 너비, 키보드 피하기를 같게 한다.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_shell.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/toast_over_sheet.dart';

/// 시트를 가운데 카드로 띄우는 화면의 가장 짧은 변(논리 픽셀). 아이패드
/// 미니(744)부터이고, 아이폰과 좁게 나눠 띄운 창은 아니다.
const double centeredSheetMinShortestSide = 700;

/// 가운데 카드의 폭. 아이폰 화면보다 조금 넓다.
const double centeredSheetWidth = 560;

/// 시트를 바닥이 아니라 화면 가운데 카드로 띄울 화면인지(2026-12-09, 사용자
/// 요청). 아이패드에서 바닥 시트는 넓은 화면 아래쪽에 좁은 기둥처럼 붙어서
/// 어색했다. 아이패드 기본 앱들이 시트를 가운데 카드로 띄우는 것과 같게 한다.
bool usesCenteredSheet(Size screen) =>
    screen.shortestSide >= centeredSheetMinShortestSide;

/// 지금 떠 있는 공통 바텀시트의 수. 0보다 크면 셸이 아래 탭 바를 숨긴다.
///
/// 아래 탭 바는 Flutter 위젯이 아니라 UiKitView로 띄운 iOS UITabBar다.
/// 그 네이티브 뷰는 자기 프레임 바깥 위쪽으로 그림자를 드리우는데, 그 영역은
/// Flutter가 시트를 올려 그리는 오버레이가 덮지 않아서 시트 위로 희미한
/// 가로 띠로 비쳤다(5차, 사용자가 여러 번 지적). 시트가 떠 있는 동안에는
/// 어차피 탭 바가 가려지므로 숨겨 둔다.
final ValueNotifier<int> openAppSheetCount = ValueNotifier<int>(0);

/// 공통 시트를 쓰지 않고 showModalBottomSheet를 직접 부르는 곳에서도
/// 탭 바 숨김만 같이 쓰려고 열어 둔다. [show]가 끝나면 다시 보인다.
/// [navigator]는 그 창이 얹히는 곳이다. 창 안에서 띄운 알림이 그 위에 보인다.
Future<T?> withNavBarHiddenForSheet<T>(
    NavigatorState navigator, Future<T?> Function() show) {
  openAppSheetCount.value++;
  return trackOpenSheet(navigator, show())
      .whenComplete(() => openAppSheetCount.value--);
}

/// 지금 화면에 아래 탭 바가 있는지. 라우터 밖(테스트 등)에서는 없다고 본다.
///
/// 떠 있는 창 안에서 또 띄울 때도 없다고 본다 - 탭 바는 그 창이 이미 숨겼으니 같은
/// 내비게이터에 얹는다. 창 안에서 [GoRouterState.of]를 부르면 안 된다. 탭 바가 없는
/// 화면(클립 보기·만들기)의 창은 셸 안쪽 내비게이터에 있는데, go_router 16.3은
/// 거기서 위로 올라가지 못하고 끝없이 돈다. 앱이 통째로 멈췄다(12-26 에뮬레이터).
bool _hasNavBar(BuildContext context) {
  if (ModalRoute.of(context)?.settings is! Page<Object?>) return false;
  try {
    return !appShellHidesNavBar(GoRouterState.of(context).uri.toString());
  } catch (_) {
    return false;
  }
}

/// 앱 공통 바텀시트. [builder]가 그린 내용만 넣으면 된다.
///
/// [fullHeight]를 켜면 화면 높이만큼 늘어날 수 있다(긴 목록·입력 폼). 끄면 내용
/// 높이만큼만 뜬다(내용은 `MainAxisSize.min`이어야 한다). 넓은 화면의 가운데
/// 카드에서는 화면의 9/16을 넘지 않는다.
/// [dismissible]을 끄면 바깥을 눌러도 닫히지 않는다.
/// [rootNavigator]를 켜면 화면 안에 내비게이터를 따로 둔 곳에서도 맨 위에 뜬다.
/// 그 화면에서 진행 창 같은 것을 루트에 띄우고 닫는다면 켜야 순서가 맞는다.
/// [scrolls]를 켜면 내용이 화면보다 길 때 밀어서 볼 수 있다. 스스로 구르지 않는
/// 내용(메뉴·확인 창처럼 `Column` 하나)은 켠다. 안 켜면 가로로 눕힌 폰이나 큰
/// 글씨에서 마지막 줄과 단추가 화면 밖에 남는다(손님 눈 목록 20 '녀', 12-25).
/// 안에 `Expanded`나 목록이 있으면 켤 수 없다.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool fullHeight = true,
  bool scrolls = false,
  bool dismissible = true,
  bool? rootNavigator,
}) {
  final hasNavBar = _hasNavBar(context);
  final WidgetBuilder content = scrolls
      ? (context) => SingleChildScrollView(child: Builder(builder: builder))
      : builder;
  openAppSheetCount.value++;
  final navigator =
      Navigator.of(context, rootNavigator: rootNavigator ?? hasNavBar);
  if (usesCenteredSheet(MediaQuery.sizeOf(context))) {
    return trackOpenSheet(
      navigator,
      showDialog<T>(
        context: context,
        useRootNavigator: rootNavigator ?? hasNavBar,
        barrierDismissible: dismissible,
        builder: (context) =>
            _CenteredSheet(fullHeight: fullHeight, builder: content),
      ),
    ).whenComplete(() => openAppSheetCount.value--);
  }
  // 탭 바는 셸의 Scaffold가 그리므로 그 위에 뜨려면 루트 내비게이터가 필요하다.
  // 탭 바가 없는 화면(과 라우터 밖)에서는 그 화면의 내비게이터에 그대로 띄운다.
  // 전에 늘 루트로 띄웠더니 화면 안에 내비게이터를 따로 둔 곳에서 시트가
  // 그 화면 밖으로 빠져나갔다.
  final localizations = MaterialLocalizations.of(context);
  final sheet = _AppSheetRoute<T>(
    openerTheme: Theme.of(context),
    // 끄면 Flutter가 시트를 화면의 9/16에서 자른다. 낮은 폰(360×640)이나 큰
    // 글자에서는 연습 알림의 '닫기'와 주고받기의 마지막 줄이 화면 밖으로
    // 나갔다(안드로이드 점검 193번). 내용 높이만큼 뜨게 늘 켠다.
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    // 창 밖 어두운 곳의 이름. 안 주면 Flutter가 '스크림'이라고 읽는다 -
    // 화면 읽기를 쓰는 사람에게 아무 뜻이 없는 말이다(손님 눈 목록 3 '머').
    barrierLabel: '창 닫기',
    barrierOnTapHint:
        localizations.scrimOnTapHint(localizations.bottomSheetLabel),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    // 화면을 거의 채우는 시트는 위가 상태 표시줄·노치에 가린다. 예전에는
    // 시트마다 useSafeArea를 켰는데, 공통으로 모으며 빠뜨려 문장 상세 위쪽
    // 칩과 아이콘이 시계에 가렸다(5차).
    useSafeArea: true,
    // 면·모서리·손잡이는 테마(app_bottom_sheet_theme.dart)가 그린다. 한때
    // 여기서 한 겹을 더 그렸는데, 시트 안쪽이 이미 자기 흰 판과 손잡이를
    // 그리는 곳이 있어 두 겹이 되면서 경계가 희미한 선으로 보였다
    // (5차, 사용자 의견).
    builder: content,
  );
  return trackOpenSheet(navigator, navigator.push(sheet))
      .whenComplete(() => openAppSheetCount.value--);
}

/// `showModalBottomSheet`가 띄우는 것과 같은 창인데, 적던 글이 있으면 끌어내려 닫을
/// 때도 뒤로 단추처럼 묻는다(손님 눈 목록 25 '어2', 12-25).
///
/// Flutter의 바닥 창은 끌어내리면 `Navigator.pop`을 바로 불러 [PopScope]를 거치지
/// 않는다. 문장·단어를 적다가 창을 끌어내리면 말없이 사라졌다. 뒤로와 창 밖을
/// 누른 것은 '쓰던 내용을 버릴까요?'를 묻는다.
class _AppSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _AppSheetRoute({
    required this.openerTheme,
    required super.builder,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.modalBarrierColor,
    required super.isScrollControlled,
    super.isDismissible,
    super.enableDrag,
    super.useSafeArea,
  });

  /// 창을 연 화면의 색. 홈은 앱 색 위에 자기 색을 얹어 쓴다.
  final ThemeData openerTheme;

  /// 연 화면의 색을 쓰되, 창이 떠 있는 동안 폰이 어두운(밝은) 화면으로 바뀌면 지금
  /// 앱의 색을 따른다. Flutter가 하는 대로 열 때의 색을 베껴 두면, 해가 지거나
  /// 배터리 절약이 켜질 때 뒤는 어두워지고 적던 창만 밝게 남았다(손님 눈 목록 25
  /// '터2', 12-25). [Theme]을 늘 같은 자리에 두어 적던 글이 지워지지 않는다.
  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final now = Theme.of(context);
    return Theme(
      data: now.brightness == openerTheme.brightness ? openerTheme : now,
      child: super.buildPage(context, animation, secondaryAnimation),
    );
  }

  @override
  bool didPop(T? result) {
    // 끌어내려 닫을 때만 창이 이미 내려가고 있다. 저장하거나 '버리기'를 골라 닫을
    // 때는 다 올라와 있다.
    final dragged = switch (controller?.status) {
      AnimationStatus.reverse || AnimationStatus.dismissed => true,
      _ => false,
    };
    if (dragged && popDisposition == RoutePopDisposition.doNotPop) {
      controller?.forward();
      // 내비게이터가 닫기를 처리하는 도중에는 물음 창을 띄울 수 없다.
      scheduleMicrotask(() {
        if (isActive) onPopInvokedWithResult(false, result);
      });
      return false;
    }
    return super.didPop(result);
  }
}

/// 음수인 쪽을 0으로 바꾼 여백. 아이패드에서 화면 키보드를 켰다 끄면 키보드
/// 높이가 음수로 올 때가 있어 앱 뿌리(app.dart)에서 이것으로 거른다.
EdgeInsets nonNegativeInsets(EdgeInsets insets) => EdgeInsets.fromLTRB(
      insets.left < 0 ? 0 : insets.left,
      insets.top < 0 ? 0 : insets.top,
      insets.right < 0 ? 0 : insets.right,
      insets.bottom < 0 ? 0 : insets.bottom,
    );

/// 넓은 화면에서 시트 내용을 담는 가운데 카드.
///
/// 내용은 바닥 시트일 때와 같은 위젯이다. 바닥 시트용으로 짠 것이라 스스로
/// 키보드 높이만큼 아래를 띄우고 안전 영역을 피하는데, 카드 안에서는 그 값들이
/// 0으로 보여서 두 번 띄우지 않는다 - 키보드는 [Dialog]가, 안전 영역은
/// showDialog가 이미 피해 주고 안쪽에는 지운 값을 내려보낸다.
class _CenteredSheet extends StatelessWidget {
  const _CenteredSheet({required this.fullHeight, required this.builder});

  final bool fullHeight;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    const inset = EdgeInsets.symmetric(horizontal: 40, vertical: 32);
    final width = math.min(centeredSheetWidth, screen.width - inset.horizontal);
    return Dialog(
      insetPadding: inset,
      backgroundColor: theme.bottomSheetTheme.modalBackgroundColor ??
          theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: width,
          maxWidth: width,
          // 바닥 시트일 때 낮게 뜨던 것은 카드에서도 낮게 둔다.
          maxHeight: fullHeight ? double.infinity : screen.height * 9 / 16,
        ),
        // 바닥 시트에서 손잡이가 차지하던 자리만큼 위를 띄운다.
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Builder(builder: builder),
        ),
      ),
    );
  }
}
