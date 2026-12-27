// 잠금 화면·이어폰의 '이전/다음'이 갈 자막 줄(손님 눈 목록 27 '조2', 12-26).
//
// 실행: flutter test test/core/shared/utils/clip_lines_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  final lines = <ClipLine>[
    (start: _ms(1000), end: _ms(3000)),
    (start: _ms(3000), end: _ms(5000)),
    (start: _ms(6000), end: _ms(8000)),
  ];

  test('줄 사이 빈 곳은 방금 지난 줄, 첫 줄 전은 -1', () {
    expect(lineIndexAt(lines, Duration.zero), -1);
    expect(lineIndexAt(lines, _ms(2999 - 60)), 0);
    expect(lineIndexAt(lines, _ms(3000)), 1);
    expect(lineIndexAt(lines, _ms(5500)), 1);
    expect(lineIndexAt(lines, _ms(99999)), 2);
  });

  test('줄 처음으로 옮긴 직후 몇 밀리초 앞으로 읽혀도 그 줄이다', () {
    expect(lineIndexAt(lines, _ms(2990)), 1);
    // 그래서 이전을 거듭 누르면 한 줄씩 계속 거슬러 간다.
    expect(skipTargetLine(lines, _ms(5995), -1), 1);
    expect(skipTargetLine(lines, _ms(2995), -1), 0);
  });

  test('첫 줄에서 이전, 마지막 줄에서 다음은 그 줄 처음', () {
    expect(skipTargetLine(lines, _ms(1500), -1), 0);
    expect(skipTargetLine(lines, _ms(7000), 1), 2);
    expect(skipTargetLine(lines, Duration.zero, -1), 0);
    expect(skipTargetLine(lines, Duration.zero, 1), 0);
  });

  test('줄이 없으면 갈 곳이 없다', () {
    expect(skipTargetLine(const [], _ms(1000), 1), isNull);
  });
}
