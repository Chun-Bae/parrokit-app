// 게시판 글 보기의 본문 칸(정리 잡 반복 424).
//
// 제목·본문·사진 줄·태그를 그린다. 본문에 남은 옛 사진 표기(`![..](..)`)는
// 글에서 빼고, 사진은 `hasImage`가 켜졌을 때만 줄로 보인다(올리기·고치기·
// 서버가 모두 `imageUrls`로 켠다 - 반복 422에서 쟀다). 커버리지 37%였다.
//
// 실행: flutter test test/features/community/board/board_post_content_section_test.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_content_section.dart';
import 'package:parrokit/features/community/shared/presentation/photo_view_screen.dart';

class _Pushed extends NavigatorObserver {
  Route<dynamic>? route;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      this.route = route;
}

Post _post({
  String content = '본문',
  bool hasImage = false,
  List<String> imageUrls = const [],
  List<String> tags = const [],
}) =>
    Post(
      id: 'p1',
      postType: boardPostType,
      category: '자유',
      title: '제목',
      content: content,
      snippet: content,
      authorId: 'u1',
      authorNickname: '앵무',
      hasImage: hasImage,
      imageUrls: imageUrls,
      tags: tags,
    );

void main() {
  Future<void> pump(WidgetTester tester, Post post,
      {List<NavigatorObserver> observers = const []}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      navigatorObservers: observers,
      home: Scaffold(
        body: SingleChildScrollView(child: BoardPostContentSection(post: post)),
      ),
    ));
  }

  testWidgets('제목과 본문을 적고, 본문의 옛 사진 표기는 빼고 다듬는다', (tester) async {
    await pump(
        tester,
        _post(
            content:
                '  첫 줄 ![사진](https://x/a.png)\n둘째 줄 ![](https://x/b.png)  '));
    expect(find.text('제목'), findsOneWidget);
    expect(find.text('첫 줄 \n둘째 줄'), findsOneWidget);
    expect(find.textContaining('!['), findsNothing);
  });

  testWidgets('사진이 있다고 켜져 있으면 사진마다 하나씩 줄로 보인다', (tester) async {
    await pump(
        tester,
        _post(
            hasImage: true,
            imageUrls: const ['https://x/a.png', 'https://x/b.png']));
    final images =
        tester.widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(
        images.map((i) => i.imageUrl), ['https://x/a.png', 'https://x/b.png']);
  });

  // 정사각형으로 잘려 세로로 긴 사진은 가운데만 보였다(손님 눈 목록 43 '커3').
  testWidgets('사진을 누르면 그 사진부터 크게 열린다', (tester) async {
    final semantics = tester.ensureSemantics();
    final pushed = _Pushed();
    await pump(
        tester,
        _post(
            hasImage: true,
            imageUrls: const ['https://x/a.png', 'https://x/b.png']),
        observers: [pushed]);
    final second = find.bySemanticsLabel('사진 2 크게 보기');
    expect(tester.getSemantics(second),
        containsSemantics(isButton: true, hasTapAction: true));
    await tester.tap(second);
    // 화면을 그리면 진짜로 사진을 받으러 간다. 무엇을 여는지만 본다.
    final screen = (pushed.route! as MaterialPageRoute<void>)
        .builder(tester.element(second)) as PhotoViewScreen;
    expect(screen.index, 1);
    expect(screen.photos, const [
      CachedNetworkImageProvider('https://x/a.png'),
      CachedNetworkImageProvider('https://x/b.png'),
    ]);
    semantics.dispose();
  });

  testWidgets('켜져 있지 않거나 주소가 없으면 사진 줄이 없다', (tester) async {
    await pump(tester, _post(imageUrls: const ['https://x/a.png']));
    expect(find.byType(CachedNetworkImage), findsNothing);

    await pump(tester, _post(hasImage: true));
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('태그는 #을 붙여 하나씩, 없으면 아무것도', (tester) async {
    await pump(tester, _post(tags: const ['쉐도잉', '미드']));
    expect(find.text('#쉐도잉'), findsOneWidget);
    expect(find.text('#미드'), findsOneWidget);

    await pump(tester, _post());
    expect(find.textContaining('#'), findsNothing);
  });
}
