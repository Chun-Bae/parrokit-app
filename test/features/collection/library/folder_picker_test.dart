import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/library/presentation/folder_picker_sheet.dart';

void main() {
  testWidgets('폴더를 트리로 보여주고 눌러서 고르면 경로를 돌려준다', (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => picked = await showFolderPicker(context,
                existingNames: ['여행', '여행/일본', '일상회화']),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('여행'), findsOneWidget);
    expect(find.text('일본'), findsOneWidget);
    expect(find.text('여행/일본'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pick-folder-여행/일본')));
    await tester.pumpAndSettle();
    expect(picked, '여행/일본');
  });

  testWidgets("폴더 안에 새 폴더를 만들면 '/'를 치지 않아도 경로가 된다", (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                picked = await showFolderPicker(context, existingNames: ['여행']),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-folder-in-여행')));
    await tester.pumpAndSettle();
    expect(find.text("'여행' 안에 새 폴더"), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('new-folder-name')), '일/본');
    await tester.pump();
    expect(find.text("'/'는 쓸 수 없어요"), findsOneWidget);
    // 그대로 만들기를 눌러도 같은 말을 한 줄 더 붙이지 않는다(안드로이드 점검 135).
    await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('folder-name-hint')), findsNothing);
    expect(find.textContaining("'/'"), findsOneWidget);
    expect(picked, isNull);
    await tester.enterText(find.byKey(const ValueKey('new-folder-name')), '일본');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
    await tester.pumpAndSettle();
    expect(picked, '여행/일본');
  });

  group('폴더가 하나도 없을 때', () {
    // 전에는 빈 창에 '아직 폴더가 없어요. 새 폴더를 만들어 주세요.'라고 적고
    // 그 위의 '새 폴더'를 누르게 했다. 첫 클립을 만드는 사람은 꼭 이 길을
    // 지나므로 한 번 덜 누르게 한다(12-28).
    Future<String? Function()> open(WidgetTester tester,
        {String? selected}) async {
      String? picked = 'unset';
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await showFolderPicker(context,
                  existingNames: const [], selected: selected),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => picked;
    }

    testWidgets('고르기 창 없이 바로 이름을 받고, 그 이름을 돌려준다', (tester) async {
      final picked = await open(tester);
      expect(find.text('폴더 고르기'), findsNothing);
      expect(find.textContaining('아직 폴더가 없어요'), findsNothing);
      expect(find.text('새 폴더'), findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('new-folder-name')), '여행');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('confirm-new-folder')));
      await tester.pumpAndSettle();
      expect(picked(), '여행');
    });

    testWidgets('이름 창을 취소하면 아무것도 고르지 않는다', (tester) async {
      final picked = await open(tester);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(picked(), isNull);
      expect(find.text('폴더 고르기'), findsNothing);
    });

    // 방금 이름만 정한 폴더는 첫 클립을 저장할 때까지 목록에 없다.
    testWidgets('이름만 정해 둔 폴더가 있으면 고르기 창을 연다', (tester) async {
      await open(tester, selected: '강의');
      expect(find.text('폴더 고르기'), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-folder-강의')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-root-folder')), findsOneWidget);
    });
  });
}
