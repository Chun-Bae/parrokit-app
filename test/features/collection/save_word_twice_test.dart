// 문장에서 단어를 두 번 눌러도 '어디에 넣을까요?' 창은 하나만 뜬다
// (손님 눈 목록 24 '버2', 12-25).
//
// 창을 열기 전에 내 단어를 서버에서 읽는다. 그동안 또 누르면 같은 창이 둘 겹쳐 떴다.
//
// 실행: flutter test test/features/collection/save_word_twice_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 0.3초 뒤에 답하는 서버.
class _SlowWords implements WordCloud {
  @override
  Future<List<MyWord>> load(String ownerId) =>
      Future.delayed(const Duration(milliseconds: 300), () => const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = _SlowWords();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() => MyWordStore.cloud = null);

  testWidgets('단어를 읽는 동안 또 눌러도 창은 하나다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    unawaited(showSentenceDetails(
      page,
      accountId: 'me',
      sentence: const DefaultConversationSentence(
        id: 's1',
        language: '영어',
        text: 'Hello there!',
        translation: '안녕!',
        pronunciation: '',
        topic: '일상',
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    final chip = find.byKey(const ValueKey('pick-word-there'));
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(chip);
    await settle();
    final sheet = find.text("'there' 어디에 넣을까요?", skipOffstage: false);
    expect(sheet, findsOneWidget);

    // 닫은 뒤에는 다시 열린다.
    Navigator.of(tester.element(sheet)).pop();
    await settle();
    expect(sheet, findsNothing);
    await tester.tap(chip);
    await settle();
    expect(sheet, findsOneWidget);
  });
}
