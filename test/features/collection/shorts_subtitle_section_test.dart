// 쇼츠 영상 위 자막 칸(정리 잡 반복 428).
//
// 원문·발음·뜻을 차례로 띄운다. 발음·뜻이 비면 그 줄은 없고, 자막을 끄면
// 칸 전체가 없다. 발음 줄은 플레이어 자막과 같은 색이다(`videoSubtitlePronColor`
// - 따로 적던 때 한쪽만 고쳐져 플레이어 발음 줄이 안 보였다, 5차). 테스트
// 파일이 없었다.
//
// 실행: flutter test test/features/collection/shorts_subtitle_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/video_subtitle_style.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/sections/shorts_page_subtitle_section.dart';

Segment _seg({String pron = 'ㅎ', String trans = '뜻'}) => Segment(
      id: 1,
      clipId: 1,
      startMs: 0,
      endMs: 1000,
      original: 'Hello',
      pron: pron,
      trans: trans,
    );

void main() {
  Future<void> pump(WidgetTester tester, Segment segment,
      {bool show = true}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child:
              ShortsPageSubtitleSection(segment: segment, showSubtitle: show),
        ),
      ),
    ));
  }

  List<String> lines(WidgetTester tester) => [
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data!,
      ];

  testWidgets('원문·발음·뜻을 위에서부터 차례로', (tester) async {
    await pump(tester, _seg(pron: '헬로', trans: '안녕'));
    expect(lines(tester), ['Hello', '헬로', '안녕']);
    final top = tester.getTopLeft(find.text('Hello')).dy;
    final mid = tester.getTopLeft(find.text('헬로')).dy;
    final bottom = tester.getTopLeft(find.text('안녕')).dy;
    expect(top < mid && mid < bottom, isTrue);
  });

  testWidgets('발음·뜻이 비면 그 줄은 없다', (tester) async {
    await pump(tester, _seg(pron: '', trans: '안녕'));
    expect(lines(tester), ['Hello', '안녕']);

    await pump(tester, _seg(pron: '헬로', trans: ''));
    expect(lines(tester), ['Hello', '헬로']);
  });

  // 아이패드에서 자막이 폰 크기 그대로라 작았다(12-29).
  testWidgets('아이패드에서는 화면 폭을 따라 커진다', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> size(Size screen) async {
      tester.view.physicalSize = screen;
      await pump(tester, _seg());
      return tester.widget<Text>(find.text('Hello')).style!.fontSize!;
    }

    expect(await size(const Size(440, 956)), 18);
    expect(await size(const Size(956, 440)), 18);
    expect(await size(const Size(820, 1180)), closeTo(18 * 820 / 600, .01));
  });

  testWidgets('자막을 끄면 칸 전체가 없다', (tester) async {
    await pump(tester, _seg(), show: false);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('발음 줄은 플레이어 자막과 같은 색, 원문·뜻은 흰색에 그림자', (tester) async {
    await pump(tester, _seg(pron: '헬로', trans: '안녕'));
    Text text(String s) => tester.widget<Text>(find.text(s));
    expect(text('헬로').style!.color, videoSubtitlePronColor);
    expect(text('Hello').style!.color, Colors.white);
    expect(text('안녕').style!.color, Colors.white);
    for (final s in ['Hello', '헬로', '안녕']) {
      expect(text(s).style!.shadows, videoSubtitleShadows, reason: s);
      expect(text(s).textAlign, TextAlign.center, reason: s);
    }
  });
}
