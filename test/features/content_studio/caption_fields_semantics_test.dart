// 클립 만들기의 칸을 화면 읽기로 쓰는 사람(손님 눈 목록 43 '처3', 12-27 아이폰).
//
// 원문·해석·발음과 시각 칸은 이름이 옆 글에만 있어, 칸에 가면 적힌 값만 읽었다.
// 줄을 밀면 나오는 '지우기'도 단추라고 읽지 않았다.
//
// 실행: flutter test test/features/content_studio/caption_fields_semantics_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/labeled_text_field.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/time_triplet_field.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester
      .pumpWidget(MaterialApp(home: Scaffold(body: Center(child: child))));

  testWidgets('원문 칸은 제 이름을 말한다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        LabeledTextField(
            label: '원문 *',
            hint: '원문 적기',
            horizontal: true,
            controller: TextEditingController(text: 'Hello')));
    expect(tester.getSemantics(find.byType(TextField)),
        containsSemantics(isTextField: true, label: '원문', value: 'Hello'));
    handle.dispose();
  });

  testWidgets('시각 칸은 시작·끝과 분·초를 말한다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        TimeTripletField(
            label: '끝',
            target: TextEditingController(text: '00:03.900'),
            showGuide: false,
            compact: true));
    for (final (i, label, value) in [
      (0, '끝 분', '00'),
      (1, '끝 초', '03'),
      (2, '끝 밀리초', '900')
    ]) {
      expect(tester.getSemantics(find.byType(TextField).at(i)),
          containsSemantics(isTextField: true, label: label, value: value));
    }
    handle.dispose();
  });

  testWidgets('줄을 밀면 나오는 칸은 단추라고 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        SwipeActionTile(
          actionWidth: 80,
          actions: [
            Expanded(
                child: Material(
                    child: InkWell(onTap: () {}, child: const Text('지우기')))),
          ],
          child: const Text('줄'),
        ));
    expect(tester.getSemantics(find.text('지우기', skipOffstage: false)),
        containsSemantics(isButton: true, label: '지우기', hasTapAction: true));
    handle.dispose();
  });
}
