// 붙은 키보드가 올라왔을 때 문장·단어 추가 시트(안드로이드 점검 3번).
//
// 에뮬레이터는 하드웨어 키보드 모드라 Gboard가 떠 있는 꼴로만 떠서 화면을
// 밀어 올리지 않는다. 실제 폰처럼 아래에 붙은 키보드(300dp)를 얹어, 고치는
// 칸과 '추가'·저장 단추가 키보드 위에 남는지 본다.
//
// 실행: flutter test test/features/home/add_sheets_keyboard_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../collection/word_collection_test.dart' show FakeAssist;

const _screen = Size(360, 740);
const _keyboard = 300.0;
const _keyboardTop = 740 - _keyboard;

Future<void> _open(WidgetTester tester, WidgetBuilder sheet,
    {bool dialog = false}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<SubscriptionProvider>.value(
    value: SubscriptionProvider(firestore: FakeFirebaseFirestore()),
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => dialog
                  ? showDialog<void>(context: context, builder: sheet)
                  : showAppSheet<void>(context: context, builder: sheet),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 칸을 눌러 초점을 주고 키보드를 올린다.
Future<void> _focusWithKeyboard(WidgetTester tester, Finder field) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pump();
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  await tester.pumpAndSettle();
}

void _expectAboveKeyboard(WidgetTester tester, Finder f, String what) {
  final r = tester.getRect(f);
  expect(r.bottom, lessThanOrEqualTo(_keyboardTop + 0.5),
      reason: '$what 아래 끝 ${r.bottom}이 키보드 위($_keyboardTop)에 있어야 한다');
  expect(r.top, greaterThanOrEqualTo(0), reason: '$what이 화면 위로 밀려나지 않는다');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  testWidgets('문장 추가: 맨 아래 발음 칸과 추가 단추가 키보드 위에 남는다', (tester) async {
    await _open(
        tester, (_) => AddSentenceScreen(language: '영어', assist: FakeAssist()));
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    await _focusWithKeyboard(tester, fields.last);

    _expectAboveKeyboard(tester, fields.last, '발음 칸');
    _expectAboveKeyboard(
        tester, find.widgetWithText(FilledButton, '추가').first, '추가 단추');
  });

  testWidgets('단어 추가: 뜻 칸이 키보드 위에 남고, 저장 단추까지 내려 볼 수 있다', (tester) async {
    await _open(
        tester,
        (_) => AddWordSheet(
            accountId: 'guest', language: '영어', assist: FakeAssist()));
    final meaning = find.byKey(const ValueKey('word-meaning'));
    await _focusWithKeyboard(tester, meaning);
    _expectAboveKeyboard(tester, meaning, '뜻 칸');

    final save = find.byKey(const ValueKey('save-word'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    _expectAboveKeyboard(tester, save, '저장 단추');
  });

  // 가로로 눕힌 폰은 자판 위에 200dp쯤만 남는다. 붙박은 제목과 저장 단추가 그
  // 자리를 다 써서 적는 칸이 하나도 안 보였다(손님 눈 목록 20 '져', 12-25).
  group('가로로 눕힌 폰에서 자판을 올려도', () {
    const screen = Size(914, 411);
    const keyboard = 210.0;
    final word = MyWord(id: 'w1', language: '영어', word: 'pen', meaning: '펜');
    const sentence = DefaultConversationSentence(
        id: 's1',
        language: '영어',
        text: 'How was your day?',
        translation: '오늘 어땠어요?',
        pronunciation: '',
        topic: '일상');

    final forms = <String, (WidgetBuilder, String)>{
      '문장 추가': (
        (_) => AddSentenceScreen(language: '영어', assist: FakeAssist()),
        'save-sentence'
      ),
      '단어 추가': (
        (_) => AddWordSheet(
            accountId: 'guest', language: '영어', assist: FakeAssist()),
        'save-word'
      ),
      '단어 고치기': (
        (_) =>
            WordEditSheet(word: word, accountId: 'guest', assist: FakeAssist()),
        'edit-word-save'
      ),
      '문장 고치기': (
        (_) => SentenceEditDialog(sentence: sentence, assist: FakeAssist()),
        'save-sentence-edit'
      ),
    };

    for (final MapEntry(key: name, value: (form, save)) in forms.entries) {
      testWidgets('$name: 모든 칸이 자판 위에 보이고 저장까지 갈 수 있다', (tester) async {
        await _open(tester, form, dialog: name == '문장 고치기');
        tester.view.physicalSize = screen;
        tester.view.padding = const FakeViewPadding(top: 24);
        await tester.pumpAndSettle();
        final count = find.byType(TextField).evaluate().length;
        expect(count, greaterThanOrEqualTo(3));
        for (var i = 0; i < count; i++) {
          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.pumpAndSettle();
          final field = find.byType(TextField).at(i);
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          await tester.tap(field);
          await tester.pump();
          tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final rect = tester.getRect(field);
          expect(rect.bottom, lessThanOrEqualTo(screen.height - keyboard),
              reason: '$i번째 칸');
          expect(field.hitTestable(), findsOneWidget, reason: '$i번째 칸이 가렸다');
          // 칸이 새로 만들어지면 초점을 잃어 자판이 도로 내려간다.
          expect(
              tester
                  .state<EditableTextState>(find.descendant(
                      of: field, matching: find.byType(EditableText)))
                  .widget
                  .focusNode
                  .hasFocus,
              isTrue,
              reason: '$i번째 칸이 초점을 잃었다');
        }
        final button = find.byKey(ValueKey(save));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
      });
    }
  });

  // 메모는 상세 창의 아래쪽에 있다. 창이 자판 자리를 비우지 않아, 메모를 누르면
  // 적는 칸이 자판 뒤에 깔리고 밀어 올릴 수도 없었다(손님 눈 목록 20 '쳐', 12-25).
  for (final (name, screen, keyboard) in const [
    ('세로', Size(411, 914), 300.0),
    ('가로로 눕힌 폰', Size(914, 411), 210.0),
  ]) {
    testWidgets('문장 상세($name): 메모가 자판 위에 보이고, 자판을 둔 채 맨 아래까지 밀린다',
        (tester) async {
      const sentence = DefaultConversationSentence(
          id: 'my-1',
          language: '영어',
          text: 'How was your day?',
          translation: '오늘 어땠어요?',
          pronunciation: '',
          topic: '일상');
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSentenceDetails(context,
                  sentence: sentence, accountId: 'guest'),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      final memo = find.byKey(const ValueKey('sentence-memo'));
      await tester.ensureVisible(memo);
      await tester.pumpAndSettle();
      await tester.tap(memo);
      await tester.pump();
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      tester.view.padding = const FakeViewPadding(top: 24);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final top = screen.height - keyboard;
      expect(tester.getRect(memo).bottom, lessThanOrEqualTo(top));
      expect(memo.hitTestable(), findsOneWidget);

      final last = find.text('내 문장에서 지우기');
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(top));
    });
  }
}
