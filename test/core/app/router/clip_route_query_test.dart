// 클립 재생 주소의 질의 키를 한 곳에서 꺼낸다(정리 잡 반복 315).
//
// 라우터는 `?clipId=`를 읽고, 화면들은 그 키를 열두 자리에서 저마다
// 붙였다(문자열로 짓기·이름 붙인 이동·고치기). 한쪽만 바뀌면 그 길로 연 플레이어가
// '잘못된 주소' 화면이 된다 — 조용하다.
//
// 실행: flutter test test/core/app/router/clip_route_query_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/router/app_routes.dart';

void main() {
  test('재생 주소는 /clips/play?clipId=7 꼴이다', () {
    expect(AppRoutes.clipIdQuery, 'clipId');
    expect(AppRoutes.clipsPlayPathOf(7), '/clips/play?clipId=7');
    // 첫 줄도 적는다. 안 적으면 보던 자리에서 열린다.
    expect(AppRoutes.clipsPlayPathOf(7, segment: 0),
        '/clips/play?clipId=7&segment=0');
  });

  test('만든 주소를 라우터가 읽는 키로 되읽으면 같은 id다', () {
    final uri = Uri.parse(AppRoutes.clipsPlayPathOf(42));
    expect(uri.path, '${AppRoutes.clipsPath}/${AppRoutes.clipsPlayPath}');
    expect(int.tryParse(uri.queryParameters[AppRoutes.clipIdQuery] ?? ''), 42);
  });

  // 반복 316: 보관함 셋이 재생 주소를 이 함수로 짓는다.
  test('보관함 홈은 재생 주소를 함수로 짓는다', () {
    for (final (path, n) in [
      (
        'lib/features/collection/library/presentation/clip_library_home.dart',
        1
      ),
    ]) {
      final code = File(path).readAsStringSync();
      expect('AppRoutes.clipsPlayPathOf('.allMatches(code).length, n,
          reason: path);
      expect(code, isNot(contains('AppRoutes.clipsPlayPath}')), reason: path);
    }
  });

  // 반복 317: 고치기 주소도 한 함수로 짓는다.
  group('고치기 주소(반복 317)', () {
    test('콜렉션 이름이 없으면 clipId만', () {
      expect(AppRoutes.clipsEditPathOf(7), '/clips/edit?clipId=7');
    });

    test('듣던 구간을 붙이고, 첫 구간이면 안 붙인다', () {
      expect(AppRoutes.clipsEditPathOf(7, segment: 0), '/clips/edit?clipId=7');
      final uri = Uri.parse(AppRoutes.clipsEditPathOf(7, segment: 23));
      expect(uri.queryParameters[AppRoutes.clipIdQuery], '7');
      expect(uri.queryParameters[AppRoutes.segmentQuery], '23');
      expect(File('lib/core/app/router/app_router.dart').readAsStringSync(),
          contains('AppRoutes.segmentQuery'));
      expect(
          File('lib/features/collection/clip/player/presentation/clip_player_screen.dart')
              .readAsStringSync(),
          contains('segment: vm.segIndex'));
    });

    test('콜렉션 이름은 인코딩해 붙이고, 라우터 키로 되읽으면 그대로', () {
      final path = AppRoutes.clipsEditPathOf(7, collectionName: '여행 & 일본#1');
      expect(path, startsWith('/clips/edit?clipId=7&collectionName='));
      final uri = Uri.parse(path);
      expect(uri.queryParameters[AppRoutes.clipIdQuery], '7');
      expect(uri.queryParameters[AppRoutes.collectionNameQuery], '여행 & 일본#1');
    });

    test('클립 목록·플레이어가 함수를 쓰고 라우터가 이름 키를 상수로 읽는다', () {
      for (final path in [
        'lib/features/collection/library/presentation/widgets/clip_list_view.dart',
        'lib/features/collection/clip/player/presentation/clip_player_screen.dart',
      ]) {
        final code = File(path).readAsStringSync();
        expect(code, contains('AppRoutes.clipsEditPathOf('), reason: path);
        expect(code, isNot(contains('AppRoutes.clipsEditPath}')), reason: path);
      }
      // 클립 목록은 보던 콜렉션을 고치기 화면에 넘긴다(전부터 그랬다).
      expect(
          File('lib/features/collection/library/presentation/widgets/clip_list_view.dart')
              .readAsStringSync()
              .replaceAll(RegExp(r'\s+'), ' '),
          contains(
              'AppRoutes.clipsEditPathOf(clip.id, collectionName: collectionName)'));
      final router =
          File('lib/core/app/router/app_router.dart').readAsStringSync();
      expect(router, isNot(contains("queryParameters['collectionName']")));
      expect(
          'queryParameters[AppRoutes.collectionNameQuery]'
              .allMatches(router)
              .length,
          2);
    });
  });

  test('이름 붙인 이동은 키 상수를 쓴다(반복 318)', () {
    for (final (path, n) in [
      (
        'lib/features/collection/clip/shorts/presentation/shorts_screen.dart',
        1
      ),
    ]) {
      final code =
          File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
      expect(
          'pushNamed( AppRoutes.clipsPlay, queryParameters: { AppRoutes.clipIdQuery:'
                  .allMatches(code)
                  .length +
              'pushNamed( AppRoutes.clipsPlay, queryParameters: {AppRoutes.clipIdQuery:'
                  .allMatches(code)
                  .length,
          n,
          reason: path);
    }
  });

  test('라우터는 키를 손으로 적지 않는다', () {
    final code = File('lib/core/app/router/app_router.dart').readAsStringSync();
    expect(code, isNot(contains("queryParameters['clipId']")));
    expect('queryParameters[AppRoutes.clipIdQuery]'.allMatches(code).length, 2,
        reason: '재생·고치기');
  });

  // 아직 손으로 적은 자리. 다음 조각에서 옮기면 이 표가 줄어든다.
  test('키를 손으로 붙이는 자리는 이것뿐이다', () {
    final pattern = RegExp(r"\?clipId=|\{'clipId':");
    final left = <String, int>{};
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        // 키를 정한 곳 자신은 뺀다(설명 주석에 예가 있다).
        .where((f) => f.path != 'lib/core/app/router/app_routes.dart')) {
      final n = pattern.allMatches(file.readAsStringSync()).length;
      if (n > 0) left[file.path] = n;
    }
    expect(left, isEmpty);
  });
}
