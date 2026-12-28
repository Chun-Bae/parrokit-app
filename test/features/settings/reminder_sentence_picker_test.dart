// 연습 알림에 쓸 문장을 고르는 창(5차).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/reminder_sentence_picker.dart';

DefaultConversationSentence s(String id, String text) =>
    DefaultConversationSentence(
      id: id,
      language: '영어',
      text: text,
      translation: '뜻 $id',
      pronunciation: '',
      topic: '',
    );

void main() {
  final sentences = [s('a', 'Hello'), s('b', 'Bye'), s('c', 'Thanks')];

  /// 창이 돌려준 값. 닫히기 전에는 비어 있다.
  late List<Set<String>?> returned;

  Future<void> open(WidgetTester tester,
      {Set<String> chosen = const {},
      List<DefaultConversationSentence>? list}) async {
    returned = [];
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                returned.add(await showReminderSentencePicker(
              context: context,
              sentences: list ?? sentences,
              chosen: chosen,
            )),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('reminder-pick-done')));
    await tester.pumpAndSettle();
    expect(find.text('알림에 쓸 문장'), findsNothing);
  }

  List<String> order(WidgetTester tester) => [
        for (final tile in tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile)))
          (tile.title! as Text).data!,
      ];

  // 고른 수와 '안 고르면 모두 써요'를 제목 아래에 따로 적던 것을 단추에
  // 합쳤다(12-29).
  testWidgets('문장을 골라 돌려준다. 몇 개를 쓰는지는 단추가 말한다', (tester) async {
    await open(tester);
    expect(find.text('내 문장 전부 쓰기'), findsOneWidget);

    await tester.tap(find.text('Hello'));
    await tester.pump();
    await tester.tap(find.text('Thanks'));
    await tester.pump();
    expect(find.text('2개만 쓰기'), findsOneWidget);

    await done(tester);
    expect(returned, [
      {'a', 'c'}
    ]);
  });

  testWidgets('이미 고른 문장은 체크된 채로 맨 위에 있다', (tester) async {
    await open(tester, chosen: {'b'});
    expect(find.text('1개만 쓰기'), findsOneWidget);
    expect(order(tester), ['Bye', 'Hello', 'Thanks']);
    final box = tester.widget<CheckboxListTile>(find.ancestor(
        of: find.text('Bye'), matching: find.byType(CheckboxListTile)));
    expect(box.value, isTrue);

    // 누를 때마다 줄이 움직이면 다음에 누를 줄을 놓친다.
    await tester.tap(find.text('Thanks'));
    await tester.pump();
    expect(order(tester), ['Bye', 'Hello', 'Thanks']);
  });

  // 고른 것은 폰에 적어 둔다. 한 폰에서 계정을 바꾸면 체크된 것이 하나도 없는데
  // '3개를 골랐어요'라고 떴다(손님 눈 목록 29 '두2', 12-26).
  testWidgets('이 계정에 없는 문장은 고른 것으로 세지 않는다', (tester) async {
    await open(tester, chosen: {'b', '앞 계정 문장', '지운 문장'});
    expect(find.text('1개만 쓰기'), findsOneWidget);
  });

  // '모두 지우기'라 적혀 있어 문장을 지우는 단추로 보였다. 다른 목록과 같은
  // 말을 쓴다(12-29).
  testWidgets('전체 선택을 누르면 모두 고르고, 전체 해제를 누르면 비운다', (tester) async {
    await open(tester);
    await tester.tap(find.text('전체 선택'));
    await tester.pump();
    expect(find.text('모두 지우기'), findsNothing);
    expect(find.text('내 문장 전부 쓰기'), findsOneWidget);

    await tester.tap(find.text('전체 해제'));
    await tester.pump();
    await tester.tap(find.text('Hello'));
    await tester.pump();
    expect(find.text('1개만 쓰기'), findsOneWidget);
  });

  // 하나하나 적어 두면 나중에 담은 문장이 알림에서 빠진다(12-29).
  testWidgets('전부 골랐으면 고른 것이 없는 것과 같이 돌려준다', (tester) async {
    await open(tester);
    await tester.tap(find.text('전체 선택'));
    await tester.pump();
    await done(tester);
    expect(returned, [isEmpty]);
  });

  // 못 읽은 때도 목록이 빈다. 전에는 '다 골랐어요'를 누르면 고른 것이 비워졌다.
  testWidgets('문장이 없으면 먼저 저장하라고 알리고, 고른 것을 비우지 않고 닫는다', (tester) async {
    await open(tester, chosen: {'b'}, list: const []);
    expect(find.text('저장한 문장이 없어요. 문장을 먼저 저장해 주세요.'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(returned, [null]);
  });
}
