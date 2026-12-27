// 음악을 틀어 둔 채 쓰는 사람(손님 눈 목록 30 '추2', 12-26 에뮬레이터).
//
// 안드로이드는 영상·소리 꾸러미가 정해 주지 않으면 트는 순간 다른 앱의 음악을 아주
// 멈춘다(다시 나오지 않는다). 쇼츠와 짧은 미리 듣기는 아이폰처럼 음악과 겹쳐 내고,
// 클립 플레이어와 자막 편집기는 주인공 소리라 음악을 멈춘다. 영상 꾸러미는 마지막에
// 정한 값을 다음 영상에도 쓰므로 **영상을 만드는 곳마다** 적어야 한다.
//
// 실행: flutter test test/core/shared/utils/music_alongside_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('안드로이드에서만 적는다. 아이폰은 세션으로 정한다', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(AppAudioSession.videoOptions(mixed: true)!.mixWithOthers, isTrue);
    expect(AppAudioSession.videoOptions(mixed: false)!.mixWithOthers, isFalse);
    expect(AppAudioSession.previewTakesTurn, isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(AppAudioSession.videoOptions(mixed: true), isNull);
    expect(AppAudioSession.previewTakesTurn, isTrue);
  });

  test('소리를 내는 영상은 만드는 곳마다 겹칠지를 적는다', () {
    // 길이와 그림만 읽고 틀지 않는다.
    const silent = {
      'lib/features/content-studio/captioning/data/services/video_meta_service.dart',
    };
    final making = RegExp(
        r'(?:VideoPlayerController|super)\.(?:file|networkUrl|asset|contentUri)\(');
    final offenders = <String>[];
    var seen = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (silent.contains(file.path)) continue;
      final code = file.readAsStringSync();
      if (!code.contains('package:video_player/video_player.dart')) continue;
      for (final m in making.allMatches(code)) {
        seen++;
        final call =
            code.substring(m.start, code.indexOf(RegExp('[;{]'), m.end));
        if (!call.contains('AppAudioSession.videoOptions(')) {
          offenders.add('${file.path}: $call');
        }
      }
    }
    expect(seen, greaterThanOrEqualTo(4));
    expect(offenders, isEmpty);
  });

  test('짧은 미리 듣기는 소리 차례를 잡지 않는다', () {
    const dir = 'lib/features/content-studio/tts/presentation';
    for (final name in [
      'widgets/tts_audio_player_widget.dart',
      'voice_sample.dart',
    ]) {
      expect(
          File('$dir/$name').readAsStringSync(),
          contains('handleAudioSessionActivation: '
              'AppAudioSession.previewTakesTurn'),
          reason: name);
    }
  });
}
