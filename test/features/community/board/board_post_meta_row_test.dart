// 게시판 글 보기의 주제·조회수 줄(정리 잡 반복 436).
//
// 주제 칩과 조회수를 둔다. 공감 수는 일부러 여기 두지 않는다(5차 - 아래
// '공감' 단추가 보여 준다. 두 곳에 두면 누를 때 바뀌는 쪽이 화면 밖일 수
// 있었다). 테스트 파일이 없었다.
//
// 지금 동작(결함 후보, 반복 436): 주제 칩에 오른쪽 화살표가 붙어 있지만
// 누를 데가 없다. 눌러도 아무 일이 없다. 맞추면 화면이 바뀌어 '거리'에 적었다.
//
// 실행: flutter test test/features/community/board/board_post_meta_row_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_meta_row.dart';

void main() {
  const post = Post(
    id: 'p1',
    postType: boardPostType,
    category: '자유',
    title: '제목',
    content: '내용',
    snippet: '내용',
    authorId: 'u1',
    authorNickname: '앵무',
    viewCount: 1234,
    likeCount: 7,
  );

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: BoardPostMetaRow(post: post)),
      ));

  testWidgets('주제 칩은 왼쪽, 조회수는 오른쪽 끝', (tester) async {
    await pump(tester);
    expect(find.text('자유'), findsOneWidget);
    expect(find.text('1234'), findsOneWidget);
    expect(find.byIcon(Icons.remove_red_eye_outlined), findsOneWidget);
    expect(tester.getTopLeft(find.text('자유')).dx,
        lessThan(tester.getTopLeft(find.text('1234')).dx));
    // 조회수는 줄 오른쪽 끝(가로 여백 18)에 붙는다.
    final screen = tester.getSize(find.byType(Scaffold)).width;
    expect(tester.getTopRight(find.text('1234')).dx, closeTo(screen - 18, 1));
  });

  // 눈 그림 옆에 수만 있어 화면 읽기가 '1234'라고만 읽었다(손님 눈 목록 5
  // '허', 12-24).
  testWidgets('조회수는 무엇의 수인지 붙여 읽힌다', (tester) async {
    await pump(tester);
    expect(find.bySemanticsLabel('조회 1234'), findsOneWidget);
  });

  testWidgets('공감 수는 여기 적지 않는다(아래 공감 단추가 보여 준다)', (tester) async {
    await pump(tester);
    expect(find.text('7'), findsNothing);
    expect(find.byIcon(Icons.favorite_border), findsNothing);
  });

  testWidgets('지금 동작(결함 후보): 주제 칩의 화살표는 누를 데가 없다', (tester) async {
    await pump(tester);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(
        find.ancestor(
            of: find.text('자유'),
            matching: find.byWidgetPredicate((w) =>
                w is InkWell ||
                w is GestureDetector ||
                w is ButtonStyleButton)),
        findsNothing);
  });
}
