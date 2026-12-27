// 자막 구간 카드의 글칸(LabeledTextField)(정리 잡 반복 499).
//
// 58줄 중 13줄이 안 돌았다. 구간 카드는 원문·해석·발음 세 칸을 이 글칸으로
// 그리고(가로, 지우기 단추 있음) 지우기 단추가 안 눌렸다. 글이 있을 때만
// 지우기가 보이고, 누르면 비우고 단추도 사라진다. 컨트롤러를 바꿔 끼우면
// 새 것을 듣고 옛 것은 놓는다. 화면이 사라지면 듣기를 놓는다.
//
// 실행: flutter test test/features/content_studio/labeled_text_field_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/labeled_text_field.dart';

/// 듣는 쪽 수를 세는 컨트롤러.
class _Ctl extends TextEditingController {
  _Ctl([String text = '']) : super(text: text);

  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

void main() {
  Future<void> pump(WidgetTester tester, Widget field) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: field)));
  }

  Finder clear() => find.byTooltip('지우기');

  // TextField도 컨트롤러를 듣는다. 글칸이 더한 몫만 보려고 그 수를 먼저 잰다.
  Future<int> baseline(WidgetTester tester) async {
    final probe = _Ctl();
    addTearDown(probe.dispose);
    await pump(tester, TextField(controller: probe));
    final n = probe.listeners;
    await tester.pumpWidget(const SizedBox());
    return n;
  }

  testWidgets('지우기는 글이 있을 때만 보이고, 누르면 비우고 사라진다', (tester) async {
    final ctl = _Ctl();
    addTearDown(ctl.dispose);
    await pump(
        tester,
        LabeledTextField(
            label: '원문',
            hint: '원문 적기',
            controller: ctl,
            clearable: true,
            horizontal: true));
    expect(find.text('원문'), findsOneWidget);
    expect(find.text('원문 적기'), findsOneWidget);
    expect(clear(), findsNothing);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    expect(clear(), findsOneWidget);

    await tester.tap(clear());
    await tester.pump();
    expect(ctl.text, isEmpty);
    expect(clear(), findsNothing);
  });

  testWidgets('처음부터 글이 있으면 지우기가 바로 보인다', (tester) async {
    final ctl = _Ctl('있음');
    addTearDown(ctl.dispose);
    await pump(
        tester,
        LabeledTextField(
            label: '해석', hint: '', controller: ctl, clearable: true));
    expect(clear(), findsOneWidget);
  });

  testWidgets('지우기를 켜지 않으면 글이 있어도 없다', (tester) async {
    final ctl = _Ctl('있음');
    addTearDown(ctl.dispose);
    await pump(
        tester, LabeledTextField(label: '발음', hint: '', controller: ctl));
    expect(clear(), findsNothing);
  });

  testWidgets('컨트롤러를 바꿔 끼우면 새 것을 듣고 옛 것은 놓는다, 사라지면 다 놓는다', (tester) async {
    final base = await baseline(tester);
    final a = _Ctl();
    final b = _Ctl('b');
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    Widget field(TextEditingController c) =>
        LabeledTextField(label: '원문', hint: '', controller: c, clearable: true);

    await pump(tester, field(a));
    expect(a.listeners, base + 1);
    expect(clear(), findsNothing);

    await pump(tester, field(b));
    expect(a.listeners, 0, reason: '옛 컨트롤러는 놓는다');
    expect(b.listeners, base + 1);
    expect(clear(), findsOneWidget, reason: '새 컨트롤러의 글로 다시 잰다');

    b.clear();
    await tester.pump();
    expect(clear(), findsNothing, reason: '새 컨트롤러를 듣는다');
    a.text = 'a';
    await tester.pump();
    expect(clear(), findsNothing, reason: '옛 컨트롤러는 안 듣는다');

    await tester.pumpWidget(const SizedBox());
    expect(b.listeners, 0);
  });

  testWidgets('세로로 두면 이름 아래 글칸, 도움말·앞 아이콘·뒤 글을 단다', (tester) async {
    await pump(
        tester,
        const LabeledTextField(
            label: '이름',
            hint: '',
            helper: '도움말',
            prefixIcon: Icons.search,
            suffixText: '초'));
    expect(find.text('도움말'), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text('초'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(TextField)).dy,
        greaterThan(tester.getBottomLeft(find.text('이름')).dy - 0.01));
  });

  // 지우기 단추가 사이에 있어, 자판의 '다음'이 그리로 가면 자판이 닫힌다.
  testWidgets("자판의 '다음'은 지우기를 건너 다음 글칸으로 간다", (tester) async {
    final original = _Ctl('hi'), ko = _Ctl();
    addTearDown(original.dispose);
    addTearDown(ko.dispose);
    await pump(
        tester,
        Column(children: [
          LabeledTextField(
              label: '원문',
              hint: '원문 적기',
              controller: original,
              clearable: true,
              horizontal: true,
              hasNext: true),
          LabeledTextField(
              label: '해석', hint: '해석 적기', controller: ko, horizontal: true),
        ]));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    final focused = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(focused.map((e) => e.focusNode.hasFocus), [false, true]);
  });
}
