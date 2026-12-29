// 자막 넣어 내보내기가 얼마나 남았는지(12-29).
//
// 전에는 영상 길이의 절반이라고 어림해, 몇십 초면 끝나는 영상에 '3분쯤 걸려요'라고
// 했다. 이제 지금까지 한 만큼과 든 시간으로 셈한다.
//
// 실행: flutter test test/features/collection/burn_time_left_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';

void main() {
  String? left(int seconds, double progress) =>
      burnTimeLeft(Duration(seconds: seconds), progress);

  test('든 시간과 한 만큼으로 남은 시간을 셈해 5초씩 올려 적는다', () {
    expect(left(10, 0.5), '10초쯤 남았어요');
    expect(left(12, 0.48), '15초쯤 남았어요');
    expect(left(30, 0.99), '5초쯤 남았어요');
  });

  test('1분 가까이부터는 분으로 적는다', () {
    expect(left(55, 0.5), '55초쯤 남았어요');
    expect(left(56, 0.5), '1분쯤 남았어요');
    expect(left(61, 0.5), '2분쯤 남았어요');
  });

  test('막 시작했거나 다 됐으면 적지 않는다', () {
    expect(left(1, 0.5), isNull);
    expect(left(10, 0.04), isNull);
    expect(left(10, 0), isNull);
    expect(left(10, 1), isNull);
  });
}
