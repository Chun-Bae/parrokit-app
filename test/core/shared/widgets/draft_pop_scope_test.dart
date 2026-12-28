// 커뮤니티 글쓰기에서 쓰던 내용이 있으면 닫기 전에 묻는다(5차).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';

void main() {
  Future<void> openWriter(WidgetTester tester, {required bool hasDraft}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (context) => DraftPopScope(
                hasDraft: hasDraft,
                child: Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.maybePop(context),
                    child: const Text('닫기'),
                  ),
                ),
              ),
            ),
          ),
          child: const Text('글쓰기'),
        ),
      ),
    ));
    await tester.tap(find.text('글쓰기'));
    await tester.pumpAndSettle();
  }

  testWidgets('쓴 것이 없으면 묻지 않고 닫힌다', (tester) async {
    await openWriter(tester, hasDraft: false);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    expect(find.text('글쓰기'), findsOneWidget);
  });

  testWidgets('쓴 것이 있으면 묻고, 계속 쓰기면 남고 버리기면 닫힌다', (tester) async {
    await openWriter(tester, hasDraft: true);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
    // 제목과 같은 말을 한 번 더 하던 줄('지금 나가면 쓴 내용이 사라져요.')은
    // 뺐다(12-28). 창에는 제목과 단추 둘뿐이다.
    expect(find.textContaining('사라져요'), findsNothing);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(Text)),
        findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.text('닫기'), findsOneWidget);

    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.text('닫기'), findsNothing);
    expect(find.text('글쓰기'), findsOneWidget);
  });

  // 창 밖을 눌러 확인 창을 닫으면(답 없음) 버리지 않고 남는다(정리 잡 반복 794,
  // 참·거짓 뒤집기). 답 없음을 만드는 테스트가 없어서 `discard ?? false`를
  // `true`로 바꿔도 다 통과했다 - 그러면 창 밖을 잘못 눌러도 쓰던 글이 사라진다.
  testWidgets('창 밖을 눌러 확인 창을 닫으면 쓰던 화면에 남는다', (tester) async {
    await openWriter(tester, hasDraft: true);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    expect(find.text('닫기'), findsOneWidget);
  });
}
