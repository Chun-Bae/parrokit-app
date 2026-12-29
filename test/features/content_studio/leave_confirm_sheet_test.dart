// 나가기 전에 묻는 시트의 모양이 **한 곳**에 있다(정리 잡 반복 106).
//
// 전에는 이 40줄이 자막 편집과 콘텐츠 제작 탭 두 곳에 똑같이 있었다. 다른
// 것은 글귀 셋뿐(제목·설명·머무르기 단추)이고, 아이콘·여백·단추 자리·색·
// 돌려주는 값이 다 같았다. **한쪽 모양을 다듬으면 다른 쪽은 옛 모양으로
// 남는다.**
//
// 실행: flutter test test/features/content_studio/leave_confirm_sheet_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/exit_confirm_sheet.dart';
import 'package:parrokit/features/content-studio/hub/presentation/widgets/content_studio_exit_confirm_sheet.dart';

/// 시트를 열고, 돌려준 값을 담아 둔다.
Future<List<bool?>> open(
  WidgetTester tester,
  Future<bool?> Function(BuildContext context) show,
) async {
  final answers = <bool?>[];
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => answers.add(await show(context)),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  return answers;
}

void main() {
  group('자막 편집에서 나가기', () {
    testWidgets('무엇이 사라지는지 적고 두 길을 준다', (tester) async {
      await open(tester, showExitConfirmSheet);

      expect(find.text('편집을 그만둘까요?'), findsOneWidget);
      expect(find.text('지금 나가면 적은 내용이 모두 사라져요.'), findsOneWidget);
      expect(find.text('계속 편집'), findsOneWidget);
      expect(find.text('나가기'), findsOneWidget);
    });

    testWidgets('계속 편집은 false, 나가기는 true', (tester) async {
      var answers = await open(tester, showExitConfirmSheet);
      await tester.tap(find.text('계속 편집'));
      await tester.pumpAndSettle();
      expect(answers, [false]);

      answers = await open(tester, showExitConfirmSheet);
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      expect(answers, [true]);
    });
  });

  group('콘텐츠 제작 탭에서 나가기', () {
    testWidgets('이 탭의 말로 적는다', (tester) async {
      await open(tester, showContentStudioExitConfirmSheet);

      expect(find.text('만들던 것을 버리고 나갈까요?'), findsOneWidget);
      // 제목이 다 말한다. 화면에 없는 이름도, 같은 말의 설명도 없다(12-29).
      expect(find.textContaining('콘텐츠 제작'), findsNothing);
      expect(find.textContaining('지금 나가면'), findsNothing);
      // 머무르기 단추의 말이 자막 쪽과 다르다. 그래서 글귀는 부르는 쪽에 둔다.
      expect(find.text('계속 만들기'), findsOneWidget);
      expect(find.text('계속 편집'), findsNothing);
    });

    testWidgets('계속 만들기는 false, 나가기는 true', (tester) async {
      var answers = await open(tester, showContentStudioExitConfirmSheet);
      await tester.tap(find.text('계속 만들기'));
      await tester.pumpAndSettle();
      expect(answers, [false]);

      answers = await open(tester, showContentStudioExitConfirmSheet);
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      expect(answers, [true]);
    });
  });

  // 되돌릴 수 없는 쪽이 위험한 색이어야 한다. 두 벌일 때는 한쪽만 바뀔 수
  // 있었다.
  testWidgets('나가기 단추만 위험한 색이다', (tester) async {
    await open(tester, showExitConfirmSheet);

    final context = tester.element(find.text('나가기'));
    final error = Theme.of(context).colorScheme.error;
    final leave = tester.widget<FilledButton>(find.ancestor(
        of: find.text('나가기'), matching: find.byType(FilledButton)));
    expect(leave.style?.backgroundColor?.resolve({}), error);
    // 머무르기 쪽은 테두리 단추다(위험한 색이 아니다).
    expect(
        find.ancestor(
            of: find.text('계속 편집'), matching: find.byType(OutlinedButton)),
        findsOneWidget);
  });

  group('손으로 적어 둔 곳이 없다', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    // 자리를 이름으로 적으면 목록 밖에 거리가 남아도 통과한다(반복 101).
    // lib 전체를 본다.
    test('시트 모양을 그리는 곳이 lib 전체에 한 곳뿐이다', () {
      final owners = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) {
            final source = code(file.path);
            return source.contains('Icons.warning_amber_rounded') &&
                source.contains('Navigator.pop(ctx, true)');
          })
          .map((file) => file.path)
          .toList();
      expect(owners, ['lib/core/shared/widgets/leave_confirm_sheet.dart']);
    });

    test('두 자리가 공용 시트를 부른다', () {
      for (final path in [
        'lib/features/content-studio/captioning/presentation/widgets/exit_confirm_sheet.dart',
        'lib/features/content-studio/hub/presentation/widgets/content_studio_exit_confirm_sheet.dart',
      ]) {
        final source = code(path);
        expect(source, contains('showLeaveConfirmSheet('), reason: path);
        // 모양을 다시 적어 두면 안 된다.
        expect(source, isNot(contains('Column(')), reason: path);
      }
    });
  });
}
