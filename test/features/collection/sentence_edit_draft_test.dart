// 문장 고치기 창에서 고친 채 뒤로·바깥을 누르면 버릴지 묻는다(안드로이드 점검 137).
//
// 문장 추가 시트와 단어 추가 창은 쓰던 내용을 버릴지 묻는데, 고치기 창만
// 뒤로 한 번에 닫혀 고친 것이 사라졌다(에뮬레이터에서 문장 끝에 글자를 덧붙이고
// 뒤로로 봄). 아무것도 안 고쳤으면 묻지 않고 닫는다.
//
// 실행: flutter test test/features/collection/sentence_edit_draft_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';

const _sentence = DefaultConversationSentence(
  id: 's1',
  language: '영어',
  text: 'Maybe you should ask her about it.',
  translation: '그 부분은 그녀에게 물어보는 게 좋겠어요.',
  pronunciation: '',
  topic: '일상',
);

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => const SentenceEditDialog(
                sentence: _sentence, assist: UnavailableSentenceAssist()),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.text('문장 고치기'), findsOneWidget);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('고친 채 뒤로를 누르면 버릴지 묻고, 계속 쓰면 그대로 남는다', (tester) async {
    await _open(tester);
    await tester.enterText(find.text('Maybe you should ask her about it.'),
        'Maybe you should ask.');
    await tester.pump();

    await _back(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('draft-keep')));
    await tester.pumpAndSettle();
    expect(find.text('문장 고치기'), findsOneWidget);
    expect(find.text('Maybe you should ask.'), findsOneWidget);

    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('draft-discard')));
    await tester.pumpAndSettle();
    expect(find.text('문장 고치기'), findsNothing);
  });

  testWidgets('아무것도 안 고쳤으면 묻지 않고 닫는다', (tester) async {
    await _open(tester);
    await _back(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    expect(find.text('문장 고치기'), findsNothing);
  });
}
