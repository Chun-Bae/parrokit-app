// 제목과 오른쪽 것들을 한 줄에 놓되, 안 들어가면 아랫줄로 내리는 머리줄.
//
// 화면 크기와 글씨를 모두 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서 홈의
// '학습 캘린더'가 '학습 / 캘린 / 더'로 글자마다 꺾이고, 보관함 문장 줄의
// '문장 관리' 단추가 화면 밖으로 밀려나 누를 수 없었다(손님 눈 목록
// 10 '푸', 12-24 에뮬레이터).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/wrapping_header.dart';

void main() {
  const leading = ValueKey('leading');
  const trailing = ValueKey('trailing');

  Future<void> pump(WidgetTester tester, double width) =>
      tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: const WrappingHeader(
              leading: [SizedBox(key: leading, width: 120, height: 30)],
              trailing: [SizedBox(key: trailing, width: 100, height: 40)],
            ),
          ),
        ),
      ));

  testWidgets('넓으면 한 줄이고 양 끝에 붙는다', (tester) async {
    await pump(tester, 400);
    final l = tester.getRect(find.byKey(leading));
    final t = tester.getRect(find.byKey(trailing));
    expect(l.left, 0);
    expect(t.right, 400);
    // 같은 줄 - 가운데 높이가 같다.
    expect(l.center.dy, t.center.dy);
  });

  testWidgets('좁으면 오른쪽 것들을 아랫줄로 내리고 밖으로 나가지 않는다', (tester) async {
    await pump(tester, 200);
    final l = tester.getRect(find.byKey(leading));
    final t = tester.getRect(find.byKey(trailing));
    expect(t.top, greaterThanOrEqualTo(l.bottom));
    expect(t.left, greaterThanOrEqualTo(0));
    expect(t.right, lessThanOrEqualTo(200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('꼭 맞게 들어가면 내리지 않는다', (tester) async {
    await pump(tester, 228); // 120 + 틈 8 + 100
    final l = tester.getRect(find.byKey(leading));
    final t = tester.getRect(find.byKey(trailing));
    expect(l.center.dy, t.center.dy);
  });
}
