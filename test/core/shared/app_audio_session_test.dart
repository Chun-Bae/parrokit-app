// 블루투스 이어폰에서 물먹은 소리가 나지 않는다(사용자 요청 2026-12-03).
//
// 블루투스 이어폰에는 음악용 길(A2DP)과 통화용 길(HFP)이 있다. 세션에 HFP를
// 허락하면 소리가 나는 순간 이어폰이 통화용으로 넘어가서, 우리 소리도 같이
// 나던 다른 앱의 음악도 전화 음질이 된다. 전에는 홈 앵무새의 읽어 주기와
// 따라 말하기 준비가 저마다 HFP를 넣었다.
//
// 실제 이어폰은 테스트에서 못 꽂는다. 여기서는 (1) 설정 값에 HFP가 없는지,
// (2) 소리를 내는 곳이 모두 그 설정 하나를 거치는지, (3) 플러그인이 넣는 HFP를
// 빼는 iOS 장치가 걸려 있는지를 지킨다.
//
// 실행: flutter test test/core/shared/app_audio_session_test.dart
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';

/// 주석을 뺀 코드 줄.
Iterable<String> _codeLines(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'));

String _code(String path) => _codeLines(path).join('\n');

/// HFP를 청하는 글자. `allowBluetoothA2dp`·`allowBluetoothA2DP`는 음악용이라
/// 걸리지 않는다. 통화 모드(voiceChat·videoChat)는 HFP를 같이 켠다.
final _handsFree = RegExp(
    r'allowBluetooth(?![A-Za-z0-9])|allowBluetoothHFP|voiceChat|videoChat');

void main() {
  group('겹쳐 나는 소리의 설정', () {
    test('음악용 길로 내고, 다른 앱 소리와 섞고, 통화용 길은 없다', () {
      final config = AppAudioSession.mixed;
      final options = config.avAudioSessionCategoryOptions!;

      // 읽어 주기와 따라 말하기가 같은 세션을 쓴다.
      expect(
          config.avAudioSessionCategory, AVAudioSessionCategory.playAndRecord);
      expect(config.avAudioSessionMode, AVAudioSessionMode.defaultMode);
      // 정확히 이 셋이다. 하나라도 더하거나 빼면 여기서 걸린다.
      expect(
          options,
          AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.allowBluetoothA2dp |
              AVAudioSessionCategoryOptions.mixWithOthers);
      expect(options.contains(AVAudioSessionCategoryOptions.allowBluetooth),
          isFalse,
          reason: 'HFP를 넣으면 이어폰이 통화용으로 넘어간다');
    });

    test('읽어 주기(flutter_tts)에 넘기는 값도 같은 설정이다', () {
      expect(AppAudioSession.ttsCategory,
          IosTextToSpeechAudioCategory.playAndRecord);
      expect(AppAudioSession.ttsOptions.toSet(), {
        IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
        IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
      });
      expect(AppAudioSession.ttsOptions,
          isNot(contains(IosTextToSpeechAudioCategoryOptions.allowBluetooth)));
    });
  });

  group('세션을 맞추는 길', () {
    late List<AudioSessionConfiguration> applied;
    late Future<void> Function(AudioSessionConfiguration) realApply;

    setUp(() {
      applied = [];
      realApply = AppAudioSession.apply;
      AppAudioSession.apply =
          (configuration) async => applied.add(configuration);
    });
    tearDown(() {
      AppAudioSession.apply = realApply;
      debugDefaultTargetPlatformOverride = null;
    });

    test('iOS에서는 겹치는 설정을 적는다', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await AppAudioSession.useMixed();
      expect(applied, [same(AppAudioSession.mixed)]);
    });

    // Android는 재생 플레이어가 이 설정을 받아 제 소리 차례까지 바꾼다.
    test('Android에서는 건드리지 않는다', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await AppAudioSession.useMixed();
      expect(applied, isEmpty);
    });

    // 따라 말하기는 전부터 플랫폼을 가리지 않고 세션을 맞췄다.
    test('따라 말하기는 어느 플랫폼에서든 맞춘다', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await AppAudioSession.useMixed(everyPlatform: true);
      expect(applied, [same(AppAudioSession.mixed)]);
    });

    group('앱을 내린 뒤 이어 말할 때', () {
      late Future<bool> Function() realActivate;
      setUp(() => realActivate = AppAudioSession.activate);
      tearDown(() => AppAudioSession.activate = realActivate);

      test('아이폰은 혼자 내는 소리로 바꿔 재생 카드와 이어폰 단추가 오게 한다', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        AppAudioSession.activate = () async => true;
        await AppAudioSession.useAway();
        expect(applied.single.avAudioSessionCategory,
            AVAudioSessionCategory.playback);
        expect(applied.single.avAudioSessionCategoryOptions, isNull);
      });

      test('안 된다고 하면 겹쳐서라도 낸다', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        for (final refuse in <Future<bool> Function()>[
          () async => false,
          () async => throw StateError('앱을 내린 뒤라 안 된다'),
        ]) {
          applied.clear();
          AppAudioSession.activate = refuse;
          await AppAudioSession.useAway();
          expect(applied.last, same(AppAudioSession.mixed));
        }
      });

      test('안드로이드는 건드리지 않는다', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await AppAudioSession.useAway();
        expect(applied, isEmpty);
      });
    });

    test('세션을 못 맞춰도 소리 내는 쪽은 넘어지지 않는다', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      AppAudioSession.apply = (_) async => throw StateError('플러그인 없음');
      await expectLater(AppAudioSession.useMixed(), completes);
    });
  });

  group('소리를 내기 직전에 세션을 맞춘다', () {
    late Future<void> Function() realPrepare;
    setUp(() => realPrepare = AudioFocus.instance.prepareSession);
    tearDown(() => AudioFocus.instance.prepareSession = realPrepare);

    test('원래 길은 AppAudioSession.useMixed다', () {
      expect(AudioFocus.instance.prepareSession, AppAudioSession.useMixed);
    });

    // 듣던 소리(클립 플레이어)를 멈춘 뒤에 세션을 바꾼다. 틀고 있는 중에
    // 바꾸면 그 플레이어가 섞이는 세션으로 넘어간다.
    test('claim은 듣던 것을 멈춘 뒤에 세션을 맞춘다', () async {
      final order = <String>[];
      Future<void> stop() async => order.add('멈춤');
      AudioFocus.instance.registerBackground(stop);
      addTearDown(() => AudioFocus.instance.unregisterBackground(stop));
      AudioFocus.instance.prepareSession = () async => order.add('세션');

      await AudioFocus.instance.claim();

      expect(order, ['멈춤', '세션']);
    });

    test('자기를 빼고 차례를 가져올 때도 세션을 맞춘다', () async {
      var prepared = 0;
      Future<void> mine() async {}
      AudioFocus.instance.registerBackground(mine);
      addTearDown(() => AudioFocus.instance.unregisterBackground(mine));
      AudioFocus.instance.prepareSession = () async => prepared++;

      await AudioFocus.instance.claim(except: mine);

      expect(prepared, 1);
    });
  });

  group('설정을 따로 적는 곳이 없다', () {
    const owner = 'lib/core/shared/utils/app_audio_session.dart';
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();

    test('Dart 코드 어디에도 통화용 블루투스를 청하는 곳이 없다', () {
      final offenders = <String>[];
      for (final file in dartFiles) {
        final lines = _codeLines(file.path).toList();
        for (var i = 0; i < lines.length; i++) {
          if (_handsFree.hasMatch(lines[i])) {
            offenders.add('${file.path}: ${lines[i].trim()}');
          }
        }
      }
      expect(offenders, isEmpty, reason: '블루투스 이어폰이 통화용으로 넘어가 물먹은 소리가 난다');
    });

    test('세션 설정을 만들거나 적는 곳은 한 파일뿐이다', () {
      final makers = <String>[];
      for (final file in dartFiles) {
        final code = _code(file.path);
        if (code.contains('AudioSessionConfiguration(') ||
            code.contains('AudioSession.instance')) {
          makers.add(file.path);
        }
      }
      expect(makers, [owner]);
    });

    test('읽어 주기의 세션을 정하는 곳은 공용 값을 넘긴다', () {
      final calls = <String>[];
      for (final file in dartFiles) {
        final code = _code(file.path).replaceAll(RegExp(r'\s+'), ' ');
        for (final match
            in RegExp(r'setIosAudioCategory\(([^;]*?)\);').allMatches(code)) {
          calls.add('${file.path}: ${match.group(1)!.trim()}');
        }
      }
      expect(calls, [
        'lib/features/home/dashboard/presentation/stage_preview_screen.dart: '
            'AppAudioSession.ttsCategory, AppAudioSession.ttsOptions',
      ]);
    });

    test('따라 말하기는 듣기 전에 공용 설정으로 세션을 맞춘다', () {
      final code = _code('lib/core/speech/phrase_recognizer.dart')
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(
          code,
          contains('Future<void> _prepareAudioSession() => '
              'AppAudioSession.useMixed(everyPlatform: true);'));
      final prepareAt = code.indexOf('await _prepareAudioSession();');
      final listenAt = code.indexOf('_speech.listen(');
      expect(prepareAt, greaterThan(0));
      expect(listenAt, greaterThan(prepareAt));
    });
  });

  // 음성 인식 플러그인(speech_to_text)은 듣기를 시작할 때마다 제 손으로
  // HFP를 넣는다. Dart에서는 막을 길이 없어 iOS 쪽에서 뺀다.
  group('iOS 쪽 장치', () {
    const guard = 'ios/Runner/AudioSessionGuard.swift';

    test('세션 카테고리를 정하는 길목 셋에서 HFP를 뺀다', () {
      final code = _code(guard).replaceAll(RegExp(r'\s+'), ' ');
      // HFP 옵션의 값. SDK에 따라 이름이 달라 값으로 적어 뒀다.
      expect(code, contains('AVAudioSession.CategoryOptions(rawValue: 0x4)'));
      expect(code, contains('return options.subtracting(handsFree)'));
      for (final original in [
        'AVAudioSession.setCategory(_:options:)',
        'AVAudioSession.setCategory(_:mode:options:)',
        'AVAudioSession.setCategory(_:mode:policy:options:)',
      ]) {
        expect(code, contains('#selector($original)'), reason: original);
      }
      // 길목마다 고친 옵션으로 넘긴다.
      expect(
          'AudioSessionGuard.withoutHandsFree(options)'.allMatches(code).length,
          3);
      expect(code, contains('method_exchangeImplementations(from, to)'));
    });

    test('플러그인을 올리기 전에 건다', () {
      final code = _code('ios/Runner/AppDelegate.swift');
      final installAt = code.indexOf('AudioSessionGuard.install()');
      final pluginsAt =
          code.indexOf('GeneratedPluginRegistrant.register(with: self)');
      expect(installAt, greaterThan(0), reason: '장치를 거는 곳이 없다');
      expect(pluginsAt, greaterThan(installAt),
          reason: '플러그인이 먼저 세션을 만지면 그때는 못 막는다');
    });

    test('Xcode 프로젝트가 그 파일을 같이 빌드한다', () {
      final project =
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(project, contains('AudioSessionGuard.swift in Sources */,'));
    });

    test('우리 iOS 코드도 HFP를 청하지 않는다', () {
      final offenders = <String>[];
      for (final file in Directory('ios/Runner')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.swift'))) {
        for (final line in _codeLines(file.path)) {
          if (_handsFree.hasMatch(line)) {
            offenders.add('${file.path}: ${line.trim()}');
          }
        }
      }
      expect(offenders, isEmpty);
    });

    // 겹쳐 나는 소리가 세션을 섞이는 쪽으로 바꿔 놓은 뒤에 클립을 다시 틀면
    // 잠금화면 조작이 듣지 않는다. 틀 때마다 제 세션으로 되돌린다.
    test('클립 플레이어는 틀 때마다 제 세션으로 되돌린다', () {
      final code = _code('ios/Runner/NativePlayer/NativePlayer.swift')
          .replaceAll(RegExp(r'\s+'), ' ');
      final playAt = code.indexOf('func play() {');
      final pauseAt = code.indexOf('func pause() {');
      expect(playAt, greaterThan(0));
      expect(code.substring(playAt, pauseAt),
          contains('activatePlaybackSession()'));

      final sessionAt =
          code.indexOf('private func activatePlaybackSession() {');
      expect(sessionAt, greaterThan(0));
      final body = code.substring(
          sessionAt, code.indexOf('private func observeAppState()'));
      expect(
          body,
          contains(
              'try? session.setCategory(.playback, mode: .moviePlayback)'));
      expect(body, contains('try? session.setActive(true)'));
    });
  });
}
