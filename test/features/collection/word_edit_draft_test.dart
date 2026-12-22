// 단어 고치기 창에서 고친 채 뒤로를 누르면 버릴지 묻는다(안드로이드 점검 153).
//
// 단어 추가 창(62번)·문장 고치기 창(137번)은 묻는데, 단어 고치기 창만 뒤로
// 한 번에 닫혀 고친 뜻·예문이 사라졌다(에뮬레이터에서 'pen' 뜻을 고치고
// 뒤로로 봄). 아무것도 안 고쳤으면 묻지 않고 닫는다.
//
// 실행: flutter test test/features/collection/word_edit_draft_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester) async {
  await MyWordStore.add('guest', language: '영어', word: 'pen', meaning: 'pen');
  final word = (await MyWordStore.loadFor('guest', '영어')).single;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: SingleChildScrollView(
                child: WordEditSheet(
                    word: word,
                    accountId: 'guest',
                    assist: const UnavailableSentenceAssist()),
              ),
            ),
          )),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.text('단어 고치기'), findsOneWidget);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('뜻을 고친 채 뒤로를 누르면 버릴지 묻고, 버리면 닫힌다', (tester) async {
    await _open(tester);
    await tester.enterText(find.widgetWithText(TextField, 'pen').last, 'penqq');
    await tester.pump();

    await _back(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.text('단어 고치기'), findsOneWidget);
    expect(find.text('penqq'), findsOneWidget);

    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.text('단어 고치기'), findsNothing);
  });

  testWidgets('아무것도 안 고쳤으면 묻지 않고 닫는다', (tester) async {
    await _open(tester);
    await _back(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    expect(find.text('단어 고치기'), findsNothing);
  });
}
