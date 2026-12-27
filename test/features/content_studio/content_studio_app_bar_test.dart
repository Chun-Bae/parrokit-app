// 콘텐츠 만들기 화면 위쪽 줄(정리 잡 반복 429).
//
// 제목, 뒤로, 가진 패롯 수, (있으면) 옵션 펼치기 단추를 둔다. 패롯을 쓰는
// 화면들이라 잔액이 바로 보여야 한다. 테스트 파일이 없었다.
//
// 지금 동작: 패롯 수를 쉼표 없이 적는다(`1230`). 더보기 지갑은 `1,230`이다 -
// 맞추면 화면 글이 바뀌어 '거리'에 적어 두었다(반복 429).
//
// 실행: flutter test test/features/content_studio/content_studio_app_bar_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_app_bar.dart';

void main() {
  late int backs;
  late int toggles;

  setUp(() {
    backs = 0;
    toggles = 0;
  });

  Future<void> pump(WidgetTester tester,
      {int coins = 42, bool withToggle = false, bool expanded = false}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: ContentStudioAppBar(
          title: '음성 만들기',
          coins: coins,
          onBack: () => backs++,
          onToggleExpand: withToggle ? () => toggles++ : null,
          isExpanded: expanded,
        ),
      ),
    ));
  }

  testWidgets('제목과 패롯 아이콘 옆에 가진 패롯 수를 보인다', (tester) async {
    await pump(tester, coins: 42);
    expect(find.text('음성 만들기'), findsOneWidget);
    expect(find.byType(CurrencyIcon), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(CurrencyIcon)).dx,
        lessThan(tester.getTopLeft(find.text('42')).dx));
  });

  testWidgets('지금 동작: 큰 수도 쉼표 없이 적는다', (tester) async {
    await pump(tester, coins: 1230);
    expect(find.text('1230'), findsOneWidget);
  });

  testWidgets('뒤로를 누르면 부른 쪽에 알린다', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('뒤로'));
    expect(backs, 1);
  });

  testWidgets('펼치기를 주지 않으면 그 단추가 없다', (tester) async {
    await pump(tester);
    expect(find.byTooltip('옵션 열기'), findsNothing);
    expect(find.byTooltip('옵션 닫기'), findsNothing);
  });

  testWidgets('접혀 있으면 열기, 펼쳐져 있으면 닫기로 읽히고 누르면 알린다', (tester) async {
    await pump(tester, withToggle: true);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
    await tester.tap(find.byTooltip('옵션 열기'));
    expect(toggles, 1);

    await pump(tester, withToggle: true, expanded: true);
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
    await tester.tap(find.byTooltip('옵션 닫기'));
    expect(toggles, 2);
  });

  // 너비 320dp에 큰 글씨(1.3배)면 뒤로 단추와 패롯 칸 사이가 좁아 제목이 '음성
  // 만…'으로 잘렸다(손님 눈 목록 14 '지', 12-24 에뮬레이터).
  testWidgets('좁고 글씨가 커도 제목을 자르지 않고 줄여서 다 보인다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, coins: 9, withToggle: true);
    expect(tester.takeException(), isNull);

    final title = find.text('음성 만들기');
    final paragraph = tester.renderObject<RenderParagraph>(title);
    expect(paragraph.didExceedMaxLines, isFalse, reason: '제목이 …으로 잘렸다');
    // 줄어든 제목이 뒤로 단추와 패롯 칸 사이에 다 들어 있다.
    final rect = tester.getRect(title);
    expect(rect.left,
        greaterThanOrEqualTo(tester.getRect(find.byTooltip('뒤로')).right - 0.5));
    expect(
        rect.right,
        lessThanOrEqualTo(
            tester.getRect(find.byType(CurrencyIcon)).left + 0.5));
  });

  testWidgets('넓으면 제목 크기는 전과 같다', (tester) async {
    await pump(tester, coins: 9, withToggle: true);
    final title = find.text('음성 만들기');
    // 줄이지 않았으면 그려진 크기와 제 크기가 같다.
    expect(tester.getRect(title).width,
        closeTo(tester.renderObject<RenderParagraph>(title).size.width, 0.01));
  });
}
