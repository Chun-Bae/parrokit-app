// 전체 화면 플레이어 단추 여백(안드로이드 점검 81번, 12-21).
//
// 세로 폰에서는 영상을 시계 방향으로 90° 돌려 그린다. '전체 화면 끝내기'를
// 돌린 판의 오른쪽 끝에서 12dp에 두면 화면 아래 끝에 붙는다. 세 단추
// 내비게이션이면 단추 줄(48dp) 안에 그려져 눌리지 않았다. 화면 아래 여백이
// 돌린 판의 오른쪽 여백으로 넘어가는지 본다.
//
// 실행: flutter test test/features/player/fullscreen_insets_test.dart
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/fullscreen_insets.dart';

void main() {
  const screen = EdgeInsets.fromLTRB(1, 24, 3, 48); // 왼·위(상태 줄)·오른·아래(단추 줄)

  test('돌리면 화면 아래 여백이 돌린 판의 오른쪽이 된다', () {
    final inset = fullscreenRotatedInsets(screen, rotated: true);
    expect(inset.right, 48); // 단추가 단추 줄 위로 올라간다
    expect(inset.left, 24);
    expect(inset.top, 3);
    expect(inset.bottom, 1);
  });

  test('돌리지 않으면 화면 여백 그대로다', () {
    expect(fullscreenRotatedInsets(screen, rotated: false), screen);
  });

  // 전에는 '전체 화면 끝내기'와 맞은편 구석의 '전체 화면 닫기'(X)가 같이 떴다.
  // 둘이 같은 일을 했다(에뮬레이터, 12-28).
  test('전체 화면에서 나가는 단추는 하나다', () {
    final source = File('lib/features/collection/clip/player/presentation/'
            'clip_player_screen.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    final start = source.indexOf('Widget _buildFullscreenBody(');
    final end = source.indexOf('Widget _buildLandscapeBody(');
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final body = source.substring(start, end);
    expect('onPressed: vm.toggleFullscreen'.allMatches(body).length, 1);
    expect(body, contains("'전체 화면 끝내기'"));
    expect(source, isNot(contains("'전체 화면 닫기'")));
  });

  // 전체 화면 영상을 언제 돌리나(손님 눈 목록 26 허2, 12-25).
  group('shouldRotateFullscreenVideo', () {
    bool rotates(Size screen, double aspect) =>
        shouldRotateFullscreenVideo(screen: screen, videoAspect: aspect);
    const phone = Size(411, 914);

    test('세워 든 폰에서 가로 영상은 돌린다', () {
      expect(rotates(phone, 16 / 9), isTrue);
      expect(rotates(phone, 4 / 3), isTrue);
      expect(rotates(phone, 0), isTrue, reason: '비율을 아직 모르면 16:9로 본다');
    });

    test('세로 영상과 정사각 영상은 세운 채 둔다', () {
      expect(rotates(phone, 9 / 16), isFalse);
      expect(rotates(phone, 1), isFalse);
    });

    test('펼친 접는 폰(거의 정사각형)에서는 돌리지 않는다', () {
      expect(rotates(const Size(690, 829), 16 / 9), isFalse);
    });

    test('세워 둔 아이패드에서도 돌리지 않는다', () {
      expect(rotates(const Size(820, 1180), 16 / 9), isFalse);
    });

    test('눕혀 든 화면에서는 돌리지 않는다', () {
      expect(rotates(const Size(914, 411), 16 / 9), isFalse);
      expect(rotates(const Size(914, 411), 9 / 16), isFalse);
    });
  });

  // 화면을 채우느라 자르던 것 → 통째로 보인다.
  for (final video in const [Size(1280, 720), Size(720, 1280)]) {
    testWidgets('$video 영상이 잘리지 않고 다 들어온다', (tester) async {
      const key = Key('video');
      await tester.pumpWidget(Center(
        child: SizedBox(
          width: 400,
          height: 300,
          child: FullscreenVideoFrame(
              videoSize: video, child: const SizedBox.expand(key: key)),
        ),
      ));
      final frame = tester.getRect(find.byType(FullscreenVideoFrame));
      final shown = tester.getRect(find.byKey(key));
      expect(shown.left, greaterThanOrEqualTo(frame.left - .01));
      expect(shown.top, greaterThanOrEqualTo(frame.top - .01));
      expect(shown.right, lessThanOrEqualTo(frame.right + .01));
      expect(shown.bottom, lessThanOrEqualTo(frame.bottom + .01));
      expect(shown.width / shown.height, closeTo(video.aspectRatio, .01));
    });
  }
}
