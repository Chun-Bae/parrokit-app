import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_import_method_dialog.dart';

Future<void> openDialog(
  WidgetTester tester,
  void Function(SentenceImportSource?) onResult,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => onResult(
              await showDialog<SentenceImportSource>(
                  context: context,
                  builder: (_) => const SentenceImportMethodDialog())),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('헤드에 제목, 바디에 도움말 1쪽, 푸터에 주소·파일 선택이 있다', (tester) async {
    await openDialog(tester, (_) {});
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('import-head')),
            matching: find.text('CSV·엑셀에서 가져오기')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('import-format-sample')), findsOneWidget);
    expect(find.byKey(const ValueKey('import-sample-image')), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    final footer = find.byKey(const ValueKey('import-footer'));
    expect(
        find.descendant(
            of: footer,
            matching: find.byKey(const ValueKey('url-import-input'))),
        findsOneWidget);
    expect(
        find.descendant(
            of: footer,
            matching: find.byKey(const ValueKey('import-from-file'))),
        findsOneWidget);
  });

  testWidgets('푸터에서 파일을 고르면 파일 방식이 돌아온다', (tester) async {
    SentenceImportSource? result;
    var done = false;
    await openDialog(tester, (value) {
      result = value;
      done = true;
    });
    await tester.tap(find.byKey(const ValueKey('import-from-file')));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(result, isNotNull);
    expect(result!.url, isNull);
  });

  testWidgets('푸터에서 주소를 입력해 가져오면 그 주소가 돌아온다', (tester) async {
    SentenceImportSource? result;
    await openDialog(tester, (value) => result = value);
    await tester.enterText(find.byKey(const ValueKey('url-import-input')),
        '  https://example.com/a.csv ');
    await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
    await tester.pumpAndSettle();
    expect(result?.url, 'https://example.com/a.csv');
  });

  // 주소를 비우거나 http로 적으면 창이 닫히고 알림만 떴다. 메뉴를 다시 열고
  // 주소를 처음부터 다시 적어야 했다(손님 눈 목록 8 '누', 12-24 에뮬레이터).
  testWidgets('쓸 수 없는 주소면 창을 닫지 않고 주소 칸 아래에 까닭을 적는다', (tester) async {
    var closed = false;
    SentenceImportSource? result;
    await openDialog(tester, (value) {
      closed = true;
      result = value;
    });
    final input = find.byKey(const ValueKey('url-import-input'));
    final confirm = find.byKey(const ValueKey('url-import-confirm'));

    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.text('주소를 적어 주세요.'), findsOneWidget);

    await tester.enterText(input, 'http://example.com/a.csv');
    await tester.pump();
    expect(find.text('주소를 적어 주세요.'), findsNothing, reason: '고쳐 적으면 지운다');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.text('https 주소만 쓸 수 있어요.'), findsOneWidget);

    // 적어 둔 주소는 그대로 남아 고치기만 하면 된다.
    expect(find.text('http://example.com/a.csv'), findsOneWidget);
    await tester.enterText(input, 'https://example.com/a.csv');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result?.url, 'https://example.com/a.csv');
  });

  testWidgets('미리 준 주소가 주소 칸에 적혀 있다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SentenceImportMethodDialog(
                initialUrl: 'https://example.com/old.csv'))));
    expect(find.text('https://example.com/old.csv'), findsOneWidget);
  });

  test('주소 칸의 까닭', () {
    expect(sentenceImportUrlProblem(''), '주소를 적어 주세요.');
    expect(sentenceImportUrlProblem('   '), '주소를 적어 주세요.');
    expect(sentenceImportUrlProblem('abc'), 'https 주소만 쓸 수 있어요.');
    expect(sentenceImportUrlProblem('https://example.com/a.csv'), isNull);
    expect(
        sentenceImportUrlProblem(
            'https://docs.google.com/spreadsheets/d/abc123/edit#gid=0'),
        isNull);
  });

  testWidgets('옆으로 넘기면 도움말 2, 3쪽이 나오고 푸터는 그대로 보인다', (tester) async {
    await openDialog(tester, (_) {});
    final pages = find.byKey(const ValueKey('import-pages'));
    final top = tester.getTopLeft(pages);

    await tester.dragFrom(top + const Offset(200, 3), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.textContaining('문장 열 하나'), findsNothing);
    expect(find.textContaining('UTF-8'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-footer')), findsOneWidget);

    await tester.dragFrom(top + const Offset(200, 3), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(find.textContaining('링크가 있는 모든 사용자 보기'), findsOneWidget);
    expect(find.text('아이클라우드 드라이브'), findsOneWidget);
    expect(find.byKey(const ValueKey('url-import-input')), findsOneWidget);
  });

  testWidgets('이전·다음 버튼으로 쪽을 넘긴다', (tester) async {
    await openDialog(tester, (_) {});
    // 첫 쪽에서는 이전을 누를 수 없다.
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('import-prev')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const ValueKey('import-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-next')));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('import-next')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const ValueKey('import-prev')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('예시 이미지를 누르면 크게 보고 닫을 수 있다', (tester) async {
    await openDialog(tester, (_) {});
    final image = find.byKey(const ValueKey('import-sample-image'));
    await tester.ensureVisible(image);
    await tester.pumpAndSettle();
    await tester.tap(image);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-sample-viewer')), findsOneWidget);
    await tester.tap(find.byTooltip('닫기').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-sample-viewer')), findsNothing);
    expect(find.byKey(const ValueKey('import-method-dialog')), findsOneWidget);
  });

  // 반복 705: 쪽 점의 `_page == i`(넓이와 색)를 `!=`로 바꿔도 통과했다.
  // 그러면 지금 쪽 점만 작고 흐려지고, 나머지가 길고 진해진다.
  testWidgets('지금 쪽의 점만 길고 진하다', (tester) async {
    await openDialog(tester, (_) {});
    final dots = find.descendant(
        of: find
            .ancestor(
                of: find.byKey(const ValueKey('import-page-label')),
                matching: find.byType(Column))
            .first,
        matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration));
    expect(dots, findsNWidgets(3));
    final primary = Theme.of(tester.element(dots.first)).colorScheme.primary;

    List<double> widths() =>
        [for (var i = 0; i < 3; i++) tester.getSize(dots.at(i)).width];
    Color? colorOf(int i) =>
        (tester.widget<Container>(dots.at(i)).decoration as BoxDecoration)
            .color;

    // 점 넓이(18·7)에 양옆 여백 3씩이 더해진다.
    expect(widths(), [24, 13, 13]);
    expect(colorOf(0), primary);
    expect(colorOf(1), isNot(primary));

    await tester.tap(find.byKey(const ValueKey('import-next')));
    await tester.pumpAndSettle();
    expect(widths(), [13, 24, 13]);
    expect(colorOf(1), primary);
    expect(colorOf(0), isNot(primary));
  });
}
