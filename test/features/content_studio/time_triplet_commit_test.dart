// 시각 세 칸(분·초·밀리초)은 세 칸을 다 떠날 때만 값을 확정한다(정리 잡 반복 664).
//
// `!(분 || 초 || 밀리초에 포커스)`를 `&&`로 하나 바꿔도 테스트가 통과했다. 그러면
// 분에서 초로 옮겨 가기만 해도 확정(`onCommitted`)이 불려, 겹침 보정이 치는 도중에
// 값을 고친다.
//
// 실행: flutter test test/features/content_studio/time_triplet_commit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/time_triplet_field.dart';

void main() {
  testWidgets('세 칸 사이를 옮겨 다닐 땐 확정하지 않고, 다 떠나면 한 번 확정한다', (tester) async {
    final target = TextEditingController(text: '00:00.000');
    addTearDown(target.dispose);
    var commits = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          TimeTripletField(
            label: 'A',
            target: target,
            showGuide: false,
            onCommitted: () => commits++,
          ),
          const TextField(key: ValueKey('elsewhere')),
        ]),
      ),
    ));
    final fields = find.descendant(
        of: find.byType(TimeTripletField), matching: find.byType(TextField));

    for (final i in [0, 1, 2, 0]) {
      await tester.tap(fields.at(i));
      await tester.pump();
    }
    expect(commits, 0, reason: '세 칸 안에서 옮겨 다녔다');

    await tester.tap(find.byKey(const ValueKey('elsewhere')));
    await tester.pump();
    expect(commits, 1);
  });

  // 반복 742: 받은 시각 칸(`target`)이 바뀌면 새 칸을 듣고 세 칸을 그 값으로
  // 채운다(`oldWidget.target != widget.target`). `==`로 바꿔도 통과했다.
  // 그러면 다른 구간으로 옮겨도 세 칸이 앞 구간의 시각을 보이고, 새 칸이
  // 바뀌어도 따라가지 않는다.
  testWidgets('받은 시각 칸이 바뀌면 새 값으로 채우고 그 칸을 따라간다', (tester) async {
    final first = TextEditingController(text: '00:01.250');
    final second = TextEditingController(text: '01:02.500');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final target = ValueNotifier(first);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<TextEditingController>(
          valueListenable: target,
          builder: (_, value, __) =>
              TimeTripletField(label: 'A', target: value, showGuide: false),
        ),
      ),
    ));
    List<String> shown() => [
          for (final f in tester.widgetList<TextField>(find.descendant(
              of: find.byType(TimeTripletField),
              matching: find.byType(TextField))))
            f.controller!.text,
        ];
    expect(shown(), ['00', '01', '250']);

    target.value = second;
    await tester.pump();
    expect(shown(), ['01', '02', '500']);

    second.text = '02:03.750';
    await tester.pump();
    expect(shown(), ['02', '03', '750']);
  });

  // 초를 치다가 다른 구간을 누르면 앞 구간의 초가 새 구간에 남았다(12-26).
  testWidgets('치던 칸도 새 구간의 숫자로 바뀌고, 앞 구간은 확정된다', (tester) async {
    final first = TextEditingController(text: '00:09.000');
    final second = TextEditingController(text: '00:12.050');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final target = ValueNotifier(first);
    final committed = <TextEditingController>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<TextEditingController>(
          valueListenable: target,
          builder: (_, value, __) => TimeTripletField(
              label: 'A',
              target: value,
              showGuide: false,
              onCommitted: () => committed.add(value)),
        ),
      ),
    ));
    final seconds = find
        .descendant(
            of: find.byType(TimeTripletField), matching: find.byType(TextField))
        .at(1);
    await tester.tap(seconds);
    await tester.pump();
    await tester.enterText(seconds, '8');
    target.value = second;
    await tester.pump();
    await tester.pump();
    expect(tester.widget<TextField>(seconds).controller!.text, '12');
    expect(first.text, '00:08.000');
    expect(committed, [first]);

    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(second.text, '00:12.050');
    expect(committed, [first, second]);
  });
}
