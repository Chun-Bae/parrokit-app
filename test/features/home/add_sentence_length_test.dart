// 문장은 200자까지 쓸 수 있다(5차, 사용자 요청: 80 → 200).

import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';

void main() {
  test('한도는 200자이고 화면이 그 값을 쓴다', () {
    expect(sentenceMaxLength, 200);
    final code = File(
            'lib/features/home/dashboard/presentation/add_sentence_screen.dart')
        .readAsStringSync();
    expect(code, contains('maxLength: sentenceMaxLength'));
    expect(code.contains('maxLength: 80'), isFalse);
  });

  // 다른 앱에서 긴 글을 붙여 넣는 사람(손님 눈 목록 3 '러', 12-24 에뮬레이터).
  group('붙여 넣은 글', () {
    const field = ValueKey('sentence-text');

    Future<void> open(WidgetTester tester) => tester.pumpWidget(
        ChangeNotifierProvider<SubscriptionProvider>.value(
            value: SubscriptionProvider(firestore: FakeFirebaseFirestore()),
            child: const MaterialApp(home: AddSentenceScreen(language: '영어'))));

    String textOf(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(field)).controller!.text;

    // 200자에서 말없이 잘렸다. 글자 수가 어디에도 안 보였다.
    testWidgets('한도를 넘는 글은 200자에서 잘리고, 다 찼다는 수를 보여 준다', (tester) async {
      await open(tester);
      expect(find.text('200/200'), findsNothing);

      await tester.enterText(find.byKey(field), 'a' * 260);
      await tester.pump();

      expect(textOf(tester).length, 200);
      expect(find.text('200/200'), findsOneWidget);
    });

    testWidgets('짧은 글에는 글자 수를 붙이지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(field), 'How was your day?');
      await tester.pump();
      expect(find.textContaining('/200'), findsNothing);
    });

    // 줄바꿈이 든 글이 그대로 들어가 문장이 두 줄로 끊겨 저장됐다.
    testWidgets('줄바꿈은 그 자리에서 빈칸으로 잇는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(field), 'Line one\nline two');
      await tester.pump();
      expect(textOf(tester), 'Line one line two');

      await tester.enterText(
          find.byKey(const ValueKey('sentence-translation')), '첫 줄\n둘째 줄');
      await tester.pump();
      expect(
          tester
              .widget<TextField>(
                  find.byKey(const ValueKey('sentence-translation')))
              .controller!
              .text,
          '첫 줄 둘째 줄');
    });
  });
}
