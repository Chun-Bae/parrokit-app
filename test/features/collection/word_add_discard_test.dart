// 단어 추가 창을 적은 채 닫을 때(안드로이드 점검 62번, 12-21).
//
// 문장 추가 창은 '쓰던 내용을 버릴까요?'를 묻는데 단어 추가 창은 뒤로 한 번에
// 적은 단어·뜻이 사라졌다. 이제 같은 확인(DraftPopScope)을 쓴다. 문장 상세에서
// 열어 미리 들어간 단어·예문은 적은 것으로 치지 않는다.
//
// 실행: flutter test test/features/collection/word_add_discard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

const _ask = '쓰던 내용을 버릴까요?';

Future<void> _open(WidgetTester tester,
    {String initialWord = '', String example = ''}) async {
  tester.view.physicalSize = const Size(440, 956);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showModalBottomSheet<WordAddResult>(
              context: context,
              isScrollControlled: true,
              builder: (_) => AddWordSheet(
                accountId: 'guest',
                language: '영어',
                initialWord: initialWord,
                example: example,
                assist: FakeAssist(),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 안드로이드 뒤로.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  testWidgets('아무것도 안 적었으면 묻지 않고 닫힌다', (tester) async {
    await _open(tester);
    await _back(tester);
    expect(find.text(_ask), findsNothing);
    expect(find.byType(AddWordSheet), findsNothing);
  });

  testWidgets('뜻을 적었으면 묻고, 계속 쓰기면 남고 버리기면 닫힌다', (tester) async {
    await _open(tester);
    await tester.enterText(find.byKey(const ValueKey('word-meaning')), '고양이');
    await tester.pump();

    await _back(tester);
    expect(find.text(_ask), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.byType(AddWordSheet), findsOneWidget);

    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.byType(AddWordSheet), findsNothing);
  });

  testWidgets('문장 상세에서 미리 넣어 준 단어·예문만 있으면 묻지 않는다', (tester) async {
    await _open(tester, initialWord: 'nuance', example: 'A subtle nuance.');
    await _back(tester);
    expect(find.text(_ask), findsNothing);
    expect(find.byType(AddWordSheet), findsNothing);
  });
}
