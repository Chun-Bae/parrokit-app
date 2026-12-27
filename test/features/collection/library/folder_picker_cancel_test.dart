// 폴더 고르기 창의 새 폴더 만들기 취소와 안내 글(정리 잡 반복 667).
//
// 두 조건을 `||`↔`&&`로 바꿔도 테스트가 통과했다.
// - 새 폴더 이름 창에서 '취소'하면 고르기 창은 그대로 둔다(`!mounted || name == null`).
//   `&&`면 취소만 해도 고르기 창까지 닫혀 아무 폴더도 고르지 않은 채 끝난다
// - '첫 클립을 넣으면 생겨요'는 고르기 창에서 이름만 정할 때만 붙인다
//   (`createsNow || renaming`이면 안 붙인다). `&&`면 보관함에서 바로 만들 때와
//   이름 바꿀 때도 붙어, 이미 생긴 폴더를 '아직 안 생겼다'고 한다
//
// 실행: flutter test test/features/collection/library/folder_picker_cancel_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/library/presentation/folder_picker_sheet.dart';

const _helper = '첫 클립을 넣으면 생겨요';

void main() {
  testWidgets('새 폴더 이름 창을 취소하면 고르기 창은 그대로다', (tester) async {
    var closed = false;
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              picked = await showFolderPicker(context, existingNames: ['여행']);
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('new-root-folder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-folder-name')), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();

    expect(closed, isFalse);
    expect(picked, isNull);
    expect(find.byKey(const ValueKey('pick-folder-여행')), findsOneWidget);
  });

  Future<void> openDialog(
      WidgetTester tester, Future<String?> Function(BuildContext) open) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('이름만 정할 때만 아직 안 생겼다고 알린다', (tester) async {
    await openDialog(tester, (c) => showNewFolderDialog(c));
    expect(find.text(_helper), findsOneWidget);
  });

  testWidgets('못 만드는 까닭이 뜨면 안내는 비켜 준다', (tester) async {
    await openDialog(tester, (c) => showNewFolderDialog(c, taken: ['여행']));
    final field = find.byKey(const ValueKey('new-folder-name'));
    await tester.enterText(field, '여행');
    // 글이 길어지면 창 너비가 조금 바뀌므로 칸에서 얼마나 들어갔는지로 잰다.
    double inset(Finder text) =>
        tester.getTopLeft(text).dx - tester.getTopLeft(field).dx;
    final helperInset = inset(find.text(_helper));
    await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
    await tester.pumpAndSettle();
    final reason = find.text("'여행' 폴더가 이미 있어요.");
    expect(reason, findsOneWidget);
    expect(find.text(_helper), findsNothing);
    expect(inset(reason), moreOrLessEquals(helperInset, epsilon: 0.5));

    // 이름을 고치면 까닭이 걷히고 안내가 돌아온다.
    await tester.enterText(field, '여행2');
    await tester.pumpAndSettle();
    expect(reason, findsNothing);
    expect(find.text(_helper), findsOneWidget);
  });

  testWidgets('바로 만들 때와 이름 바꿀 때는 그 안내를 안 붙인다', (tester) async {
    await openDialog(tester, (c) => showNewFolderDialog(c, createsNow: true));
    expect(find.text(_helper), findsNothing);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();

    await openDialog(
        tester, (c) => showRenameFolderDialog(c, currentName: '여행'));
    expect(find.text(_helper), findsNothing);
  });

  // 돌려주는 이름의 앞뒤 빈칸(정리 잡 반복 879). 다른 테스트는 창을 열고 닫기만 해서
  // `Navigator.pop(context, _controller.text.trim())`의 `.trim()`을 빼도 통과했다 -
  // 그러면 '  여행  '이라는 빈칸 붙은 폴더가 '여행' 옆에 따로 생기고, 이름을 바꿀 때도 빈칸이 붙는다.
  testWidgets('만들기·바꾸기는 앞뒤 빈칸을 뗀 이름을 돌려준다', (tester) async {
    String? result;
    await openDialog(tester, (c) async {
      result = await showNewFolderDialog(c, createsNow: true);
      return result;
    });
    await tester.enterText(
        find.byKey(const ValueKey('new-folder-name')), '  여행  ');
    await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
    await tester.pumpAndSettle();
    expect(result, '여행');

    await openDialog(tester, (c) async {
      result = await showRenameFolderDialog(c, currentName: '여행');
      return result;
    });
    await tester.enterText(
        find.byKey(const ValueKey('new-folder-name')), ' 해외여행 ');
    await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
    await tester.pumpAndSettle();
    expect(result, '해외여행');
  });

  // 반복 704: 고른 폴더 표시(`folder.path == widget.selected`)를 `!=`로
  // 바꿔도 통과했다. 그러면 고른 폴더만 체크가 빠지고 나머지에 다 붙는다.
  testWidgets('지금 고른 폴더 줄에만 체크가 붙는다', (tester) async {
    await openDialog(
        tester,
        (c) => showFolderPicker(c,
            existingNames: ['여행', '여행/일본', '일상회화'], selected: '여행/일본'));

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('pick-folder-여행/일본')),
            matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
  });
}
