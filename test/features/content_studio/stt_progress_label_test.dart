// 자막 만들기 진행 카드의 '번역 중' 단계 글(정리 잡 반복 665).
//
// 묶음 진행 수는 번역 중이고 전체 수를 알 때만 붙인다
// (`sttTotal > 0 && sttState == translating`). 테스트가 없어서 `||`로 바꿔도
// 통과했다 - 그러면 수를 모르는 번역 중엔 '(0/0)'이, 다른 단계에선 남은 수가 붙는다.
//
// 실행: flutter test test/features/content_studio/stt_progress_label_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/stt_progress_card.dart';

void main() {
  Future<void> show(WidgetTester tester, SttProcessState state, int progress,
          int total) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SttProgressCard(
              sttState: state, sttProgress: progress, sttTotal: total),
        ),
      ));

  testWidgets('번역 중이고 전체 수를 알면 진행 수를 붙인다', (tester) async {
    await show(tester, SttProcessState.translating, 2, 5);
    expect(find.text('번역 중 (2/5)'), findsOneWidget);
  });

  testWidgets('번역 중이어도 전체 수를 모르면 수를 안 붙인다', (tester) async {
    await show(tester, SttProcessState.translating, 0, 0);
    expect(find.text('번역 중'), findsOneWidget);
    expect(find.textContaining('(0/0)'), findsNothing);
  });

  testWidgets('다른 단계에서는 남은 수가 있어도 붙이지 않는다', (tester) async {
    await show(tester, SttProcessState.transcribing, 1, 5);
    expect(find.text('번역 중'), findsOneWidget);
    expect(find.textContaining('(1/5)'), findsNothing);
  });

  // 반복 736: 지금 단계 줄에만 도는 표시를 둔다(`sttState == state`).
  // `!=`로 바꿔도 통과했다. 그러면 지금 단계는 빈 동그라미가 되고, 아직 안 한
  // 다음 단계가 돈다(지난 단계는 체크가 먼저라 그대로다).
  testWidgets('지금 단계 줄만 돌고, 지난 단계는 체크, 다음 단계는 빈 동그라미', (tester) async {
    await show(tester, SttProcessState.transcribing, 0, 0);
    Finder row(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
    Finder inRow(String label, Finder what) =>
        find.descendant(of: row(label), matching: what);

    expect(inRow('오디오 추출', find.byIcon(Icons.check_circle)), findsOneWidget);
    expect(
        inRow('음성 인식', find.byType(CircularProgressIndicator)), findsOneWidget);
    expect(inRow('번역 중', find.byType(CircularProgressIndicator)), findsNothing);
    expect(inRow('번역 중', find.byIcon(Icons.circle_outlined)), findsOneWidget);
  });
}
