import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';

class TtsVoiceCache {
  static final TtsVoiceCache _instance = TtsVoiceCache._internal();
  factory TtsVoiceCache() => _instance;
  TtsVoiceCache._internal();

  List<TtsElevenLabsVoice>? _elevenLabsVoices;
  List<TtsElevenLabsVoice>? get elevenLabsVoices => _elevenLabsVoices;

  Future<List<TtsElevenLabsVoice>>? _fetching;

  /// 세션 캐시: 메모리에 데이터가 없으면 서버에서 받아오고, 있으면 메모리 값을 반환합니다.
  ///
  /// 받는 중에 또 부르면 같은 것을 기다린다. 엔진을 고르면 미리 받기 시작하고,
  /// 창을 열면 그것을 이어 기다린다(12-26). 못 받으면 남기지 않아 다시 받는다.
  Future<List<TtsElevenLabsVoice>> fetchElevenLabsVoicesIfNeeded(
      TtsRemoteDataSource dataSource) async {
    if (_elevenLabsVoices case final voices?) return voices;
    return _fetching ??= _fetch(dataSource).whenComplete(() {
      _fetching = null;
    });
  }

  Future<List<TtsElevenLabsVoice>> _fetch(
      TtsRemoteDataSource dataSource) async {
    final data = await dataSource.listElevenLabsVoices();
    return _elevenLabsVoices = data.map(TtsElevenLabsVoice.fromJson).toList();
  }

  /// [voiceId]로 고른 목소리. 안 골랐으면 목록의 첫 목소리(고르기 창이 체크해
  /// 두는 것). 목록을 아직 못 받았으면 null.
  TtsElevenLabsVoice? chosen(String voiceId) {
    final voices = _elevenLabsVoices ?? const <TtsElevenLabsVoice>[];
    return voiceId.isEmpty
        ? voices.firstOrNull
        : voices.where((v) => v.id == voiceId).firstOrNull;
  }

  // 나중에 Google TTS 등 다른 보이스 모델이 필요하면 여기에 동일하게 추가할 수 있습니다.
}
