// 클립마다 보던 자리를 기기에 적는 곳(손님 눈 목록 40 '자3', 12-26).
//
// 실행: flutter test test/core/content/clip_places_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_places.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const minute = Duration(minutes: 1);
  const place = Duration(seconds: 12);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('적은 대로 돌려주고, 안 적은 클립은 없다', () async {
    await ClipPlaces.save(7, place, length: minute);
    expect(await ClipPlaces.of(7, length: minute), place);
    expect(await ClipPlaces.of(8, length: minute), isNull);
  });

  test('소리로 듣다 적을 때는 길이를 몰라도 전에 적은 길이를 지킨다', () async {
    await ClipPlaces.save(7, place, length: minute);
    await ClipPlaces.save(7, const Duration(seconds: 30));
    expect(await ClipPlaces.of(7, length: minute), const Duration(seconds: 30));
    expect(await ClipPlaces.of(7, length: place), isNull);
  });

  test('길이가 다르면 같은 번호를 쓰는 다른 클립이다', () async {
    await ClipPlaces.save(7, place, length: minute);
    expect(await ClipPlaces.of(7, length: const Duration(seconds: 59)), isNull);
  });

  test('오래 안 본 것부터 잊는다', () async {
    for (var i = 0; i < ClipPlaces.keep; i++) {
      await ClipPlaces.save(i, place, length: minute);
    }
    await ClipPlaces.save(0, place, length: minute); // 다시 봤다
    await ClipPlaces.save(500, place, length: minute);
    expect(await ClipPlaces.of(0, length: minute), place);
    expect(await ClipPlaces.of(1, length: minute), isNull);
    expect(await ClipPlaces.of(500, length: minute), place);
  });

  test('적어 둔 글이 깨졌어도 클립은 열리고 다시 적힌다', () async {
    SharedPreferences.setMockInitialValues(
        {'parrokit.clip.places.v1.device': '{"7":'});
    expect(await ClipPlaces.of(7, length: minute), isNull);
    await ClipPlaces.save(7, place, length: minute);
    expect(await ClipPlaces.of(7, length: minute), place);
  });
}
