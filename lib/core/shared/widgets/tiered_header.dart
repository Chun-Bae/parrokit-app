// 스크롤하면 접히는 머리줄을 n단으로 쌓는 모듈(5차 332, 사용자 요청).
//
// 커뮤니티 앱바가 하던 일(제목 줄은 올라가 사라지고, 탭 줄은 맨 위에 붙어
// 버티다가 마지막에 사라지고, 필터 줄은 같이 접힌다)을 화면마다 다시 짜지 않게
// 단(tier) 목록으로 받는다. 1단이든 3단이든 같은 규칙으로 움직인다.

import 'package:flutter/material.dart';

/// 머리줄 한 단.
class HeaderTier {
  const HeaderTier({
    required this.height,
    required this.child,
    this.sticky = false,
    this.textLines = 1,
  });

  /// 이 단의 높이(픽셀). 단마다 다를 수 있다. 글자 크기가 기본일 때 값이다.
  final double height;

  /// 이 단에 세로로 쌓인 글줄 수. 글자를 키우면 줄마다 늘어난 만큼 단을
  /// 높인다([scaledFor]). 높이가 고정이라 큰 글자에서 아래가 잘렸다(2026-12-09).
  final int textLines;

  /// 글자 배율 [scaler]에 맞춘 단. 기본 크기 이하로는 줄이지 않는다.
  HeaderTier scaledFor(TextScaler scaler) {
    final grow = textGrowth(scaler, lines: textLines);
    if (grow <= 0) return this;
    return HeaderTier(
      height: height + grow,
      sticky: sticky,
      textLines: textLines,
      child: child,
    );
  }

  final Widget child;

  /// 맨 위에 붙어 버틸지. 붙은 단은 아래 단들이 다 접힌 뒤에야 같이 올라간다.
  /// 탭 줄처럼 '어디에 있는지'를 계속 보여 줘야 하는 단에 쓴다.
  final bool sticky;
}

/// 머리줄 한 글줄의 기본 높이. 단 안의 글자는 대부분 14~16pt라 줄 높이가
/// 이쯤이다. 글자를 키울 때 단을 얼마나 높일지 잴 때 쓴다.
const double headerLineHeight = 22;

/// 글자 배율 [scaler]에서 글줄 [lines]개가 기본보다 얼마나 높아지는지.
/// 높이를 숫자로 박아 둔 칸이 큰 글자에서 잘리지 않게 그만큼 더한다.
/// 기본보다 작은 글자에서는 0이다(칸을 줄이지는 않는다).
double textGrowth(TextScaler scaler, {int lines = 1}) {
  final grow = lines * (scaler.scale(headerLineHeight) - headerLineHeight);
  return grow > 0 ? grow : 0;
}

/// [tiers]를 위에서부터 쌓아 접히는 머리줄을 만든다.
///
/// `SliverPersistentHeader(floating: true, delegate: TieredHeaderDelegate(...))`
/// 꼴로 `NestedScrollView`의 headerSliverBuilder에 넣어 쓴다.
class TieredHeaderDelegate extends SliverPersistentHeaderDelegate {
  TieredHeaderDelegate({required this.tiers, this.background});

  final List<HeaderTier> tiers;

  /// 머리줄 바탕색. 비우면 테마의 surface.
  final Color? background;

  @override
  double get minExtent => 0;

  @override
  double get maxExtent =>
      tiers.fold<double>(0, (sum, tier) => sum + tier.height);

  /// [index]번 단의 위쪽 좌표. 접힌 양([shrinkOffset])에 따라 달라진다.
  @visibleForTesting
  double topOf(int index, double shrinkOffset) {
    final before = tiers.take(index).fold<double>(0, (s, t) => s + t.height);
    if (!tiers[index].sticky) return before - shrinkOffset;

    // 붙는 단: 자기 자리까지는 같이 올라오고, 맨 위에 닿으면 아래 단들이
    // 다 접힐 때까지 버틴다. 그 뒤에는 같이 올라간다.
    final after = tiers.skip(index + 1).fold<double>(0, (s, t) => s + t.height);
    if (shrinkOffset <= before) return before - shrinkOffset;
    if (shrinkOffset <= before + after) return 0;
    return (before + after) - shrinkOffset;
  }

  /// 그리는 차례. 붙는 단이 위로 오게 나중에 그린다.
  @visibleForTesting
  List<int> paintOrder() {
    final normal = <int>[];
    final sticky = <int>[];
    for (var i = 0; i < tiers.length; i++) {
      (tiers[i].sticky ? sticky : normal).add(i);
    }
    return [...normal.reversed, ...sticky];
  }

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final surface = background ?? Theme.of(context).colorScheme.surface;
    return Container(
      color: surface,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          for (final index in paintOrder())
            Positioned(
              top: topOf(index, shrinkOffset),
              left: 0,
              right: 0,
              height: tiers[index].height,
              child: Container(color: surface, child: tiers[index].child),
            ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant TieredHeaderDelegate old) =>
      old.tiers.length != tiers.length ||
      old.background != background ||
      List.generate(tiers.length, (i) => i).any((i) =>
          old.tiers[i].height != tiers[i].height ||
          old.tiers[i].sticky != tiers[i].sticky ||
          old.tiers[i].child != tiers[i].child);
}

/// 탭을 옮긴 뒤에도 탭 줄이 보이게 머리줄([scroll]의 바깥 자리)을 편다.
///
/// 머리줄 높이는 탭마다 다른데 접힌 만큼은 그대로 넘어간다. 머리줄이 높은 문장
/// 탭을 내려 보다가 '단어'를 누르면, 낮은 머리줄은 통째로 접혀 방금 누른 탭 줄이
/// 사라졌다. 다시 '문장'으로 가려면 화면을 한 번 쓸어내려야 했다(12-28).
///
/// [above]는 탭 줄 위에 있는 단의 높이, [row]는 탭 줄의 높이다. 새 탭의 목록이 맨
/// 위에 있으면 그 탭의 칩 줄까지 편다.
void keepTabRowVisible(
  NestedScrollViewState scroll, {
  required double above,
  required double row,
}) {
  final header = scroll.outerController;
  if (!header.hasClients) return;
  final atTop = scroll.innerController.positions
      .every((list) => !list.hasPixels || list.pixels <= 0);
  final most = atTop ? above : header.position.maxScrollExtent - row;
  final open = most - header.offset;
  // 목록은 두고 머리줄만 편다.
  if (open < 0) header.position.pointerScroll(open);
}

/// 접히는 머리줄 + 본문. 화면에서 바로 쓰는 껍데기.
class TieredHeaderScroll extends StatelessWidget {
  const TieredHeaderScroll({
    super.key,
    required this.tiers,
    required this.body,
    this.controller,
    this.background,
    this.scrollKey,
  });

  final List<HeaderTier> tiers;
  final Widget body;
  final ScrollController? controller;
  final Color? background;

  /// 머리줄과 본문 목록을 함께 맨 위로 올릴 때 쓴다(아래 탭을 다시 눌렀을 때).
  final GlobalKey<NestedScrollViewState>? scrollKey;

  @override
  Widget build(BuildContext context) {
    return NestedScrollView(
      key: scrollKey,
      controller: controller,
      floatHeaderSlivers: true,
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverPersistentHeader(
          floating: true,
          delegate: TieredHeaderDelegate(
            tiers: [
              for (final tier in tiers)
                tier.scaledFor(MediaQuery.textScalerOf(context)),
            ],
            background: background,
          ),
        ),
      ],
      body: body,
    );
  }
}
