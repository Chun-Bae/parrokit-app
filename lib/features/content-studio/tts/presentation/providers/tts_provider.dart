import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/settings/subscription/presentation/not_enough_parrots_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_tab_names.dart';

import '../../data/data_sources/tts_remote_data_source.dart';
import '../../data/repositories/tts_generation_repository_impl.dart';
import '../../data/repositories/tts_voice_cache.dart';
import '../../domain/models/tts_elevenlabs_models.dart';
import '../../domain/models/tts_gemini_models.dart';
import '../../domain/models/tts_google_models.dart';
import '../../domain/models/tts_language.dart';
import '../../domain/repositories/tts_generation_repository.dart';
import '../../domain/usecases/generate_tts_usecase.dart';
import 'tts_provider_settings.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';

/// 만드는 중에 화면을 떠났을 때.
const String ttsKeepsGoingMessage = '음성을 다 만들면 알려 드릴게요.';

class TtsProvider extends ChangeNotifier {
  late final GenerateTtsUseCase _useCase;
  final UserProvider userProvider;

  TtsProvider({required this.userProvider, GenerateTtsUseCase? useCase}) {
    _useCase = useCase ??
        GenerateTtsUseCase(
          TtsGenerationRepositoryImpl(TtsRemoteDataSource()),
        );
  }

  /// 만드는 중에 화면을 떠난 것. 끝까지 만들고, 화면을 다시 열면 이어 쓴다.
  ///
  /// 전에는 만드는 중에 나가면 패롯은 쓰고 소리는 못 들었다. 나간 뒤에 '음성 생성
  /// 완료!'만 떴다(12-29).
  static TtsProvider? _left;
  String? _leftOwner;

  /// 음성 만들기 화면이 쓸 것. 만드는 중에 떠난 것이 있으면 그것이다.
  static TtsProvider forStudio(UserProvider userProvider) {
    final left = _left;
    _left = null;
    if (left != null) {
      if (left._leftOwner == userProvider.currentUser?.id) return left;
      left._drop();
    }
    return TtsProvider(userProvider: userProvider);
  }

  @visibleForTesting
  static void leave(TtsProvider provider) {
    _left = provider;
    provider._leftOwner = provider.userProvider.currentUser?.id;
  }

  @visibleForTesting
  static void forgetLeft() => _left = null;

  // provider별 설정. 서로 다른 필드만 갖고 있어 값이 새어 들어갈 수 없다.
  final GoogleTtsSettings _google = GoogleTtsSettings();
  final ElevenLabsTtsSettings _elevenLabs = ElevenLabsTtsSettings();
  final GeminiTtsSettings _gemini = GeminiTtsSettings();

  String _text = '';
  String get text => _text;

  String get voiceId => switch (_providerType) {
        TtsProviderType.google => _google.voiceId,
        TtsProviderType.elevenlabs => _elevenLabs.voiceId,
        TtsProviderType.gemini => _gemini.voiceId,
      };

  /// 실제로 읽을 구글 목소리. 안 골랐으면 기본으로 쓰는 것이고, 목록을 아직 못
  /// 받아 무엇일지 모르면 빈 글이다.
  String get googleVoiceInUse => _google.voiceId.isNotEmpty
      ? _google.voiceId
      : defaultGoogleVoice(_language, _availableVoices) ?? '';

  // 배우는 말로 시작한다(5차 360). 전에는 한국어로 열려서, 영어 문장을
  // 그대로 만들면 한국어 목소리가 영어를 읽었다.
  String _language = defaultTtsLanguageCode;
  String get language => _language;

  TtsProviderType _providerType = TtsProviderType.google;
  TtsProviderType get providerType => _providerType;

  String? get modelId => switch (_providerType) {
        TtsProviderType.google => null,
        TtsProviderType.elevenlabs => _elevenLabs.modelId,
        TtsProviderType.gemini => _gemini.modelId,
      };

  double get speakingRate => _google.speakingRate;

  double get pitch => _google.pitch;

  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  double get elevenLabsStability => _elevenLabs.stability;

  double get elevenLabsSimilarityBoost => _elevenLabs.similarityBoost;

  double get elevenLabsStyle => _elevenLabs.style;

  bool get elevenLabsUseSpeakerBoost => _elevenLabs.useSpeakerBoost;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _generatedFilePath;
  String? get generatedFilePath => _generatedFilePath;

  List<Map<String, dynamic>> _availableVoices = [];
  List<Map<String, dynamic>> get availableVoices => _availableVoices;

  bool _isLoadingVoices = false;
  bool get isLoadingVoices => _isLoadingVoices;

  /// 보이스 목록을 불러오지 못했는지. 전에는 실패해도 빈 목록이 돼
  /// '선택 (기본값)'으로 보여, 목록이 원래 없는 것인지 못 가져온 것인지
  /// 알 수 없었다. 네트워크가 느리면 '목록 불러오는 중...'에서 끝나지 않았다
  /// (5차).
  bool _voicesFailed = false;
  bool get voicesFailed => _voicesFailed;

  /// 이보다 오래 걸리면 못 가져온 것으로 본다.
  ///
  /// 공용 값에서 꺼낸다(정리 잡 반복 129). 전에는 15초를 손으로 적어 뒀는데,
  /// **목소리 목록(5차 395)이 바로 `remote_call_timeout.dart`를 만들게 한 세
  /// 결함 중 하나**다. 공용 값을 다듬으면(8초 → 15초가 그랬다) 여기만 옛
  /// 값으로 남는다.
  static const voicesTimeout = shortCallTimeout;

  /// 현재 스크립트 기준 예상 소모 패롯.
  int get estimatedCost => _calculateCoinCost(_text.length);

  /// 고른 엔진·모델에서 1패롯으로 읽는 글자 수. 글을 적기 전의 값 안내.
  int get charsPerParrot => _currentCharsPerParrot();

  /// 넘는 글은 한도까지만 받는다.
  ///
  /// 전에는 넘으면 통째로 버렸다. 화면의 칸은 보이는 글자로 세고 여기는 코드
  /// 단위로 세어, 이모지가 하나라도 든 긴 글을 붙여 넣으면 아무 말 없이 빈 칸이
  /// 됐다(12-26).
  void updateText(String newText) {
    _text = _withinLimit(newText);
    notifyListeners();
  }

  static String _withinLimit(String text) {
    if (text.length <= maxTtsTextLength) return text;
    final kept = StringBuffer();
    for (final letter in text.characters) {
      if (kept.length + letter.length > maxTtsTextLength) break;
      kept.write(letter);
    }
    return kept.toString();
  }

  /// 이 화면에서 목소리를 만졌거나 쓰던 것을 이어받았는지. 그랬으면 지난번에
  /// 쓴 목소리로 덮지 않는다.
  bool _choicesTouched = false;
  bool get choicesTouched => _choicesTouched;

  /// 고른 엔진·언어·목소리와 자세한 설정. 기기에 남겨 두는 꼴이다.
  Map<String, Object?> get choices => {
        'provider': _providerType.name,
        'language': _language,
        'google': {
          'voiceId': _google.voiceId,
          'speakingRate': _google.speakingRate,
          'pitch': _google.pitch,
        },
        'elevenlabs': {
          'voiceId': _elevenLabs.voiceId,
          'modelId': _elevenLabs.modelId,
          'stability': _elevenLabs.stability,
          'similarityBoost': _elevenLabs.similarityBoost,
          'style': _elevenLabs.style,
          'useSpeakerBoost': _elevenLabs.useSpeakerBoost,
        },
        'gemini': {
          'voiceId': _gemini.voiceId,
          'modelId': _gemini.modelId,
        },
      };

  /// 남겨 둔 [choices]를 되살린다. 없거나 이제 안 파는 것은 처음 값으로 둔다.
  void applyChoices(Map<String, dynamic> saved) {
    T? read<T>(String engine, String name) {
      final settings = saved[engine];
      final value = settings is Map ? settings[name] : null;
      return value is T ? value : null;
    }

    double? number(String engine, String name) =>
        read<num>(engine, name)?.toDouble();

    _choicesTouched = true;
    _providerType =
        TtsProviderType.values.asNameMap()[saved['provider']] ?? _providerType;
    if (supportedTtsLanguages.any((l) => l.ttsCode == saved['language'])) {
      _language = saved['language'] as String;
    }
    _google
      ..voiceId = read('google', 'voiceId') ?? ''
      ..speakingRate = number('google', 'speakingRate') ?? 1.0
      ..pitch = number('google', 'pitch') ?? 0.0;
    final elevenModel = read<String>('elevenlabs', 'modelId');
    _elevenLabs
      ..voiceId = read('elevenlabs', 'voiceId') ?? ''
      ..modelId =
          elevenLabsModels.any((m) => m.id == elevenModel) ? elevenModel : null
      ..stability = number('elevenlabs', 'stability') ?? _elevenLabs.stability
      ..similarityBoost =
          number('elevenlabs', 'similarityBoost') ?? _elevenLabs.similarityBoost
      ..style = number('elevenlabs', 'style') ?? _elevenLabs.style
      ..useSpeakerBoost =
          read('elevenlabs', 'useSpeakerBoost') ?? _elevenLabs.useSpeakerBoost;
    final geminiModel = read<String>('gemini', 'modelId');
    _gemini
      ..voiceId = read('gemini', 'voiceId') ?? ''
      ..modelId =
          geminiModels.any((m) => m.id == geminiModel) ? geminiModel : null;
    notifyListeners();
    _prepareElevenLabsVoices();
  }

  /// ElevenLabs 목록은 처음 받을 때 20초 가까이 걸리기도 한다. 창을 열기 전에
  /// 받기 시작한다. 못 받으면 창에서 다시 받는다.
  void _prepareElevenLabsVoices() {
    if (_providerType != TtsProviderType.elevenlabs) return;
    unawaited(() async {
      try {
        final voices = await TtsVoiceCache()
            .fetchElevenLabsVoicesIfNeeded(TtsRemoteDataSource());
        // 기억해 둔 목소리가 그새 없어졌으면 비운다. 두면 만들 때마다 실패한다.
        if (!voices.any((v) => v.id == _elevenLabs.voiceId)) {
          _elevenLabs.voiceId = '';
        }
        notifyListeners();
      } catch (e) {
        AppLogger.e('[TTS] ElevenLabs 목소리를 미리 못 받음', error: e);
      }
    }());
  }

  void updateVoiceId(String newVoiceId) {
    _choicesTouched = true;
    switch (_providerType) {
      case TtsProviderType.google:
        _google.voiceId = newVoiceId;
      case TtsProviderType.elevenlabs:
        _elevenLabs.voiceId = newVoiceId;
      case TtsProviderType.gemini:
        _gemini.voiceId = newVoiceId;
    }
    notifyListeners();
  }

  void updateLanguage(String newLanguage) {
    _choicesTouched = true;
    // 구글 목소리는 한 언어의 것이다. 새 목록을 못 받으면 옛 언어의 목소리가
    // 남아 서버가 거절했다(12-26).
    if (newLanguage != _language) _google.voiceId = '';
    _language = newLanguage;
    notifyListeners();
  }

  void updateProviderType(TtsProviderType newProviderType) {
    if (newProviderType == _providerType) return;
    _choicesTouched = true;
    _providerType = newProviderType;
    notifyListeners();
    _prepareElevenLabsVoices();
  }

  void updateModelId(String? newModelId) {
    _choicesTouched = true;
    switch (_providerType) {
      case TtsProviderType.google:
        break; // Google TTS는 modelId 개념이 없음
      case TtsProviderType.elevenlabs:
        _elevenLabs.modelId = newModelId;
      case TtsProviderType.gemini:
        _gemini.modelId = newModelId;
    }
    notifyListeners();
  }

  void updateSpeakingRate(double rate) {
    _choicesTouched = true;
    _google.speakingRate = rate;
    notifyListeners();
  }

  void updatePitch(double newPitch) {
    _choicesTouched = true;
    _google.pitch = newPitch;
    notifyListeners();
  }

  void updateElevenLabsStability(double value) {
    _choicesTouched = true;
    _elevenLabs.stability = value;
    notifyListeners();
  }

  void updateElevenLabsSimilarityBoost(double value) {
    _choicesTouched = true;
    _elevenLabs.similarityBoost = value;
    notifyListeners();
  }

  void updateElevenLabsStyle(double value) {
    _choicesTouched = true;
    _elevenLabs.style = value;
    notifyListeners();
  }

  void updateElevenLabsUseSpeakerBoost(bool value) {
    _choicesTouched = true;
    _elevenLabs.useSpeakerBoost = value;
    notifyListeners();
  }

  /// 보이스 목록 조회 요청 번호. 언어를 바꾸면 올라간다.
  int _voicesRequestId = 0;

  Future<void> fetchAvailableVoices() async {
    if (_providerType != TtsProviderType.google) return;

    final requestId = ++_voicesRequestId;
    final requestedLanguage = _language;

    _isLoadingVoices = true;
    _voicesFailed = false;
    notifyListeners();

    try {
      final voices = await _useCase.repository
          .listVoices(requestedLanguage)
          .timeout(voicesTimeout);

      // 기다리는 동안 언어가 또 바뀌었으면 이 목록은 버린다. 언어 고르기
      // 시트는 updateLanguage 직후 이 함수를 await 없이 부르므로, 빠르게
      // 두 번 고르면 늦게 끝난 옛 조회가 이긴다. 그러면 다른 언어의 보이스
      // 목록이 뜰 뿐 아니라, 아래 "목록에 없으면 초기화"가 멀쩡히 고른
      // 보이스를 지워 버린다.
      if (requestId != _voicesRequestId) return;

      _availableVoices = voices;

      // 언어가 바뀌었는데 현재 선택된 voiceId가 새 언어 목록에 없다면 초기화
      if (_google.voiceId.isNotEmpty) {
        final exists = voices.any((v) => v['name'] == _google.voiceId);
        if (!exists) {
          _google.voiceId = '';
        }
      }
    } catch (e) {
      AppLogger.e('[TTS][Provider] Failed to load voices', error: e);
      if (requestId != _voicesRequestId) return;
      _availableVoices = [];
      _voicesFailed = true;
    } finally {
      if (requestId == _voicesRequestId) {
        _isLoadingVoices = false;
        notifyListeners();
      }
    }
  }

  Future<void> generateTts() async {
    if (_text.trim().isEmpty) return;

    final cost = _calculateCoinCost(_text.length);
    if (userProvider.coins < cost) {
      // 할 수 있는 일(광고 보기·구독)을 시트로 알린다(5차 4단계).
      unawaited(showNotEnoughParrots(needed: cost, have: userProvider.coins));
      return;
    }

    AppLogger.i(
        '[TTS][Provider] Starting generateTts provider=${_providerType.name} text_length=${_text.length}');
    // 못 만들면 앞서 만든 소리를 그대로 둔다. 전에는 다시 만들다 인터넷이
    // 끊기면 이미 패롯을 치른 소리까지 사라졌다(12-29).
    final before = _generatedFilePath;
    _isGenerating = true;
    _errorMessage = null;
    _generatedFilePath = null;
    notifyListeners();

    try {
      var charged = 0;
      final path = await _useCase.call(
        serverCharge: true,
        onCharged: (value) => charged = value,
        text: _text,
        language: _language,
        provider: _providerType,
        voiceId: await _voiceToSend(),
        modelId: modelId,
        speakingRate: _google.speakingRate,
        pitch: _google.pitch,
        elevenLabsSettings: _providerType == TtsProviderType.elevenlabs
            ? ElevenLabsVoiceSettings(
                stability: _elevenLabs.stability,
                similarityBoost: _elevenLabs.similarityBoost,
                style: _elevenLabs.style,
                useSpeakerBoost: _elevenLabs.useSpeakerBoost,
              )
            : null,
      );
      AppLogger.i(
          '[TTS][Provider] generateTts success path_length=${path.length}');
      _generatedFilePath = path;

      // 패롯은 서버(generateTts)가 만들기 전에 깎고, 실패하면 돌려준다.
      // 잔액은 사용자 문서 구독으로 화면에 반영된다. 기기에 캐시된 음성을
      // 다시 꺼낸 경우는 서버를 부르지 않아 깎이지 않는다.
      showToast(
        charged > 0 ? '음성 생성 완료! ($charged패롯 소모)' : '음성 생성 완료!',
        action: _hasLeft ? (label: '듣기', onPressed: _openVoiceMaker) : null,
      );
    } catch (e) {
      AppLogger.e(
          '[TTS][Provider] generateTts failed provider=${_providerType.name}',
          error: e);
      _errorMessage = ttsErrorText(e);
      _generatedFilePath = before;
      if (_hasLeft) {
        showToast(
          _errorMessage!,
          action: (label: '열기', onPressed: _openVoiceMaker),
        );
      }
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }

  bool get _hasLeft => identical(_left, this);

  static void _openVoiceMaker() {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    unawaited(GoRouter.of(context)
        .push('${AppRoutes.contentStudioHubPath}?tab=$studioVoiceTab'));
  }

  /// 서버에 보낼 목소리. null이면 서버의 기본 목소리.
  Future<String?> _voiceToSend() async {
    if (voiceId.isNotEmpty) return voiceId;
    switch (_providerType) {
      case TtsProviderType.google:
        if (defaultGoogleVoice(_language, _availableVoices) case final name?) {
          return name;
        }
        if (serverKnowsDefaultVoice(_language)) return null;
        await fetchAvailableVoices();
        return defaultGoogleVoice(_language, _availableVoices);
      case TtsProviderType.elevenlabs:
        // 고르기 창은 첫 목소리에 체크를 해 두는데 서버의 기본은 다른
        // 목소리였다. 남자 목소리로 보이고 여자 목소리가 나왔다(12-26).
        return TtsVoiceCache().chosen('')?.id;
      case TtsProviderType.gemini:
        return null;
    }
  }

  /// 쓰던 글과 함께 남겨 둔 음성을 다시 건다. 이미 패롯을 치른 소리다.
  void restoreGenerated(String path) {
    if (_isGenerating || _generatedFilePath != null) return;
    _generatedFilePath = path;
    notifyListeners();
  }

  /// 이 Provider는 콘텐츠 제작 화면에서 만들어지고 화면을 떠나면 dispose된다.
  /// 만드는 중이면 남겨 두지만([_left]), 목소리 목록을 받는 중에 떠나면 dispose
  /// 뒤에 notifyListeners가 불린다.
  /// debug 빌드에서는 ChangeNotifier의 assert에 걸려 빨간 화면이 뜨고,
  /// release에서는 조용히 넘어간다. 개발 중에만 터지는 종류라 더 늦게 보인다.
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    if (_isGenerating && !_disposed) {
      _left = this;
      _leftOwner = userProvider.currentUser?.id;
      // 화면을 치우는 중에는 알림을 띄울 수 없다.
      scheduleMicrotask(() {
        if (_hasLeft && _isGenerating) showToast(ttsKeepsGoingMessage);
      });
      return;
    }
    _disposed = true;
    super.dispose();
  }

  /// 떠난 것을 이어 쓰지 않는다(다른 계정이 만들던 것).
  void _drop() {
    _disposed = true;
    super.dispose();
  }

  /// 보이스 선택 화면에서 짧은 예문으로 미리듣기 오디오를 생성합니다.
  /// 실패 시 null을 반환하며, 메인 생성 상태(`generatedFilePath` 등)는 건드리지 않습니다.
  Future<String?> previewGoogleVoice(String voiceId) async {
    try {
      return await _useCase.repository.generateTts(
        text: getLanguageByTtsCode(_language).previewText,
        language: _language,
        provider: TtsProviderType.google,
        voiceId: voiceId,
      );
    } catch (e) {
      AppLogger.e('[TTS][Provider] previewGoogleVoice failed voiceId=$voiceId',
          error: e);
      return null;
    }
  }

  int _calculateCoinCost(int textLength) {
    if (textLength <= 0) return 0;
    final charsPerParrot = _currentCharsPerParrot();
    return ((textLength + charsPerParrot - 1) ~/ charsPerParrot)
        .clamp(1, 1 << 30);
  }

  /// 현재 선택된 엔진/모델 기준 1패롯이 커버하는 글자 수.
  int _currentCharsPerParrot() {
    switch (_providerType) {
      case TtsProviderType.google:
        return googleTtsCharsPerParrot;
      case TtsProviderType.elevenlabs:
        final id = _elevenLabs.modelId ?? defaultElevenLabsModelId;
        return elevenLabsModels
            .firstWhere((m) => m.id == id, orElse: () => elevenLabsModels.first)
            .charsPerParrot;
      case TtsProviderType.gemini:
        final id = _gemini.modelId ?? defaultGeminiTtsModelId;
        return geminiModels
            .firstWhere((m) => m.id == id, orElse: () => geminiModels.first)
            .charsPerParrot;
    }
  }
}
