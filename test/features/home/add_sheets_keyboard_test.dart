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
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../collection/word_collection_test.dart' show FakeAssist;

const _screen = Size(360, 740);
const _keyboard = 300.0;
const _keyboardTop = 740 - _keyboard;

Future<void> _open(WidgetTester tester, WidgetBuilder sheet) async {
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
              onPressed: () => showAppSheet<void>(
                  context: context, builder: (c) => sheet(c)),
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
}
