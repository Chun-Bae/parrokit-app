// 음성 만들기 화면 상태: 패롯 세기·만들기·엔진별 설정(정리 잡 반복 226).
//
// `tts_provider.dart`는 161줄 중 31줄만 돌았다(목소리 목록 불러오기만, `tts_voice_load_test.dart`).
// 남은 것은 패롯이 걸린 길이다:
// - 예상 패롯 = 글자 수를 엔진·모델의 '1패롯당 글자'로 올림 나눔(빈 글은 0)
// - 패롯이 모자라면 서버를 안 부른다(경계: 딱 맞으면 부른다), 서버에 깎으라고(serverCharge) 보낸다
// - 엔진마다 목소리·모델이 따로 남는다, 고른 엔진의 설정만 보낸다
// - 미리듣기는 만든 음성 상태를 건드리지 않는다
// - 목소리 목록: 늦게 온 옛 언어 목록은 버리고, 새 목록에 없는 목소리는 비운다
//
// 실행: flutter test test/features/content_studio/tts_provider_generate_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/usecases/generate_tts_usecase.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

class _Wallet extends Fake implements UserProvider {
  _Wallet(this.coins);
  @override
  int coins;
  String owner = 'me';
  @override
  AppUser? get currentUser => AppUser(id: owner, parrots: coins);
}

class _Repo implements TtsGenerationRepository {
  final calls = <Map<String, Object?>>[];
  Object? failWith;
  int charge = 0;
  Completer<String>? hold;

  /// 언어마다 목록. 그 언어에 Completer가 있으면 그걸 기다린다.
  final voices = <String, List<Map<String, dynamic>>>{};
  final voiceHolds = <String, Completer<void>>{};
  int voiceCalls = 0;

  @override
  Future<String> generateTts({
    required String text,
    required String language,
    TtsProviderType provider = TtsProviderType.google,
    String? voiceId,
    String? modelId,
    double? speakingRate,
    double? pitch,
    ElevenLabsVoiceSettings? elevenLabsSettings,
    bool serverCharge = false,
    void Function(int chargedParrots)? onCharged,
  }) async {
    calls.add({
      'text': text,
      'language': language,
      'provider': provider,
      'voiceId': voiceId,
      'modelId': modelId,
      'speakingRate': speakingRate,
      'pitch': pitch,
      'eleven': elevenLabsSettings?.toJson(),
      'serverCharge': serverCharge,
    });
    if (hold != null) return hold!.future;
    if (failWith != null) throw failWith!;
    onCharged?.call(charge);
    return '/tmp/out.mp3';
  }

  @override
  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async {
    voiceCalls++;
    await voiceHolds[languageCode]?.future;
    return voices[languageCode] ?? const [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late _Wallet wallet;
  late TtsProvider vm;

  setUp(() {
    repo = _Repo();
    wallet = _Wallet(1000);
    vm = TtsProvider(userProvider: wallet, useCase: GenerateTtsUseCase(repo));
  });

  int charsPer(List<dynamic> models, String id) =>
      models.firstWhere((m) => m.id == id).charsPerParrot as int;

  group('예상 패롯', () {
    test('구글은 1패롯당 글자로 올림 나눔, 빈 글은 0', () {
      expect(vm.estimatedCost, 0);
      vm.updateText('a');
      expect(vm.estimatedCost, 1);
      vm.updateText('a' * googleTtsCharsPerParrot);
      expect(vm.estimatedCost, 1);
      vm.updateText('a' * (googleTtsCharsPerParrot + 1));
      expect(vm.estimatedCost, 2);
    });

    test('일레븐랩스·제미나이는 고른 모델(없으면 기본, 모르는 모델이면 첫째) 기준', () {
      vm.updateText('a' * 120);
      vm.updateProviderType(TtsProviderType.elevenlabs);
      final eleven = charsPer(elevenLabsModels, defaultElevenLabsModelId);
      expect(vm.estimatedCost, (120 + eleven - 1) ~/ eleven);
      vm.updateModelId('no-such-model');
      final first = elevenLabsModels.first.charsPerParrot;
      expect(vm.estimatedCost, (120 + first - 1) ~/ first);

      vm.updateProviderType(TtsProviderType.gemini);
      final gemini = charsPer(geminiModels, defaultGeminiTtsModelId);
      expect(vm.estimatedCost, (120 + gemini - 1) ~/ gemini);
    });

    test('글 한도를 넘는 입력은 받지 않는다', () {
      vm.updateText('a' * maxTtsTextLength);
      vm.updateText('a' * (maxTtsTextLength + 1));
      expect(vm.text.length, maxTtsTextLength);
    });
  });

  group('만들기', () {
    test('빈 글이면 아무것도 안 한다', () async {
      vm.updateText('   ');
      await vm.generateTts();
      expect(repo.calls, isEmpty);
    });

    test('패롯이 1 모자라면 서버를 안 부른다', () async {
      vm.updateText('안녕');
      wallet.coins = vm.estimatedCost - 1;
      await vm.generateTts();
      expect(repo.calls, isEmpty);
      expect(vm.isGenerating, isFalse);
    });

    test('딱 맞으면 서버가 깎게 보내고, 구글 설정만 붙이고, 빈 목소리는 null', () async {
      vm.updateText('안녕');
      vm.updateSpeakingRate(1.2);
      vm.updatePitch(-2);
      wallet.coins = vm.estimatedCost;
      repo.charge = 1;
      await vm.generateTts();
      expect(repo.calls.single, {
        'text': '안녕',
        'language': defaultTtsLanguageCode,
        'provider': TtsProviderType.google,
        'voiceId': null,
        'modelId': null,
        'speakingRate': 1.2,
        'pitch': -2.0,
        'eleven': null,
        'serverCharge': true,
      });
      expect(vm.generatedFilePath, '/tmp/out.mp3');
      expect(vm.isGenerating, isFalse);
      expect(vm.errorMessage, isNull);
    });

    test('일레븐랩스면 그 목소리·모델·세부 설정을 보낸다', () async {
      vm.updateText('hello');
      vm.updateProviderType(TtsProviderType.elevenlabs);
      vm.updateVoiceId('v-eleven');
      vm.updateModelId('eleven_flash_v2_5');
      vm.updateElevenLabsStability(0.3);
      vm.updateElevenLabsSimilarityBoost(0.6);
      vm.updateElevenLabsStyle(0.1);
      vm.updateElevenLabsUseSpeakerBoost(false);
      await vm.generateTts();
      final call = repo.calls.single;
      expect(call['provider'], TtsProviderType.elevenlabs);
      expect(call['voiceId'], 'v-eleven');
      expect(call['modelId'], 'eleven_flash_v2_5');
      expect(call['eleven'], {
        'stability': 0.3,
        'similarity_boost': 0.6,
        'style': 0.1,
        'use_speaker_boost': false,
      });
    });

    test('실패하면 사람 말로 적고, 만든 음성은 없다', () async {
      vm.updateText('안녕');
      repo.failWith =
          Exception('[firebase_functions/failed-precondition] 패롯이 부족합니다');
      await vm.generateTts();
      expect(vm.errorMessage, '패롯이 모자라요. 더 채우고 다시 해 주세요.');
      expect(vm.generatedFilePath, isNull);
      expect(vm.isGenerating, isFalse);
    });

    test('만드는 동안 화면을 떠나도 넘어지지 않는다', () async {
      vm.updateText('안녕');
      repo.hold = Completer<String>();
      final pending = vm.generateTts();
      expect(vm.isGenerating, isTrue);
      vm.dispose();
      repo.hold!.complete('/tmp/late.mp3');
      await pending;
    });

    // 전에는 만드는 중에 나가면 패롯은 쓰고 소리는 못 들었다(12-29).
    group('만드는 중에 떠나면', () {
      setUp(TtsProvider.forgetLeft);
      tearDown(TtsProvider.forgetLeft);

      Future<void> leaveWhileMaking() {
        vm.updateText('안녕');
        repo.hold = Completer<String>();
        final pending = vm.generateTts();
        vm.dispose();
        return pending;
      }

      test('다시 열 때 만들던 것을 이어 쓰고, 다 된 소리가 있다', () async {
        final pending = leaveWhileMaking();
        final again = TtsProvider.forStudio(wallet);
        expect(identical(again, vm), isTrue);
        expect(again.isGenerating, isTrue);
        var heard = 0;
        again.addListener(() => heard++);
        repo.hold!.complete('/tmp/late.mp3');
        await pending;
        expect(again.generatedFilePath, '/tmp/late.mp3');
        expect(heard, greaterThan(0));
        again.dispose();
        expect(identical(TtsProvider.forStudio(wallet), vm), isFalse,
            reason: '다 만든 뒤에 나가면 새로 연다');
      });

      test('안 보는 사이 다 되거나 못 만들어도 다시 열면 그대로 있다', () async {
        final pending = leaveWhileMaking();
        repo.hold!.completeError(StateError('x'));
        await pending;
        final again = TtsProvider.forStudio(wallet);
        expect(again.text, '안녕');
        expect(again.isGenerating, isFalse);
        expect(again.errorMessage, isNotNull);
        again.dispose();
      });

      test('다른 계정이면 이어 쓰지 않는다', () async {
        final pending = leaveWhileMaking();
        wallet.owner = 'other';
        final again = TtsProvider.forStudio(wallet);
        expect(identical(again, vm), isFalse);
        expect(again.text, isEmpty);
        repo.hold!.complete('/tmp/late.mp3');
        await pending;
      });
    });
  });

  group('엔진별 설정', () {
    test('목소리는 엔진마다 따로 남고, 구글에는 모델이 없다', () {
      vm.updateVoiceId('g-voice');
      vm.updateModelId('ignored');
      expect(vm.modelId, isNull);
      vm.updateProviderType(TtsProviderType.gemini);
      expect(vm.voiceId, isNot('g-voice'));
      vm.updateVoiceId('gem-voice');
      vm.updateProviderType(TtsProviderType.google);
      expect(vm.voiceId, 'g-voice');
      vm.updateProviderType(TtsProviderType.gemini);
      expect(vm.voiceId, 'gem-voice');
    });

    test('같은 엔진을 다시 고르면 알리지 않는다', () {
      var notified = 0;
      vm.addListener(() => notified++);
      vm.updateProviderType(TtsProviderType.google);
      expect(notified, 0);
    });
  });

  group('미리듣기', () {
    test('지금 언어의 예문을 구글로 만들고, 만든 음성 상태는 그대로', () async {
      final path = await vm.previewGoogleVoice('g-1');
      expect(path, '/tmp/out.mp3');
      final call = repo.calls.single;
      expect(call['text'],
          getLanguageByTtsCode(defaultTtsLanguageCode).previewText);
      expect(call['provider'], TtsProviderType.google);
      expect(call['voiceId'], 'g-1');
      expect(call['serverCharge'], isFalse);
      expect(vm.generatedFilePath, isNull);
    });

    test('실패하면 null', () async {
      repo.failWith = Exception('x');
      expect(await vm.previewGoogleVoice('g-1'), isNull);
      expect(vm.errorMessage, isNull);
    });
  });

  group('목소리 목록', () {
    test('구글이 아니면 묻지 않는다', () async {
      repo.voices[defaultTtsLanguageCode] = [
        {'name': 'x'}
      ];
      vm.updateProviderType(TtsProviderType.elevenlabs);
      await vm.fetchAvailableVoices();
      expect(repo.voiceCalls, 0);
      expect(vm.isLoadingVoices, isFalse);
      expect(vm.availableVoices, isEmpty);
    });

    test('새 목록에 없는 목소리는 비우고, 있으면 둔다', () async {
      repo.voices['ko-KR'] = [
        {'name': 'keep'}
      ];
      vm.updateLanguage('ko-KR');
      vm.updateVoiceId('keep');
      await vm.fetchAvailableVoices();
      expect(vm.voiceId, 'keep');
      vm.updateVoiceId('gone');
      await vm.fetchAvailableVoices();
      expect(vm.voiceId, '');
    });

    test('늦게 온 옛 언어 목록은 버린다', () async {
      repo.voices['ja-JP'] = [
        {'name': 'ja'}
      ];
      repo.voices['en-US'] = [
        {'name': 'en'}
      ];
      repo.voiceHolds['ja-JP'] = Completer<void>();
      vm.updateLanguage('ja-JP');
      final old = vm.fetchAvailableVoices();
      vm.updateLanguage('en-US');
      await vm.fetchAvailableVoices();
      repo.voiceHolds['ja-JP']!.complete();
      await old;
      expect([for (final v in vm.availableVoices) v['name']], ['en']);
      expect(vm.isLoadingVoices, isFalse);
    });
  });

  // 전에는 다시 만들다 인터넷이 끊기면 이미 패롯을 치른 소리까지 사라졌다(12-29).
  test('다시 만들다 못 만들면 앞서 만든 음성이 남는다', () async {
    vm.updateText('안녕');
    await vm.generateTts();
    vm.updateText('안녕하세요');
    repo.failWith = StateError('끊김');
    await vm.generateTts();
    expect(vm.errorMessage, isNotNull);
    expect(vm.generatedFilePath, '/tmp/out.mp3');
  });
}
