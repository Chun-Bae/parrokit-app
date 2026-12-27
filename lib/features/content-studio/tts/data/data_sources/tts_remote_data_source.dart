import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:parrokit/features/content-studio/shared/server_charge.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'dart:convert';
import 'package:parrokit/core/shared/utils/request_id.dart';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/file_has_content.dart';
import '../../domain/repositories/tts_generation_repository.dart';

class TtsRemoteDataSource {
  /// 테스트가 서버 함수를 끼울 수 있게 받는다(정리 잡 반복 207). 안 주면 전처럼
  /// `FirebaseFunctions.instance`를 쓴다 - 부를 때 처음 열어서, 이 객체를 만들기만
  /// 해서는 Firebase를 건드리지 않는다.
  TtsRemoteDataSource({FirebaseFunctions? functions}) : _functions = functions;

  final FirebaseFunctions? _functions;
  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  /// 아직 끝나지 않은 TTS 청에 붙은 요청 id. 서버가 장부 키(`tts_{id}`)로 쓴다.
  ///
  /// 왜 들고 있나(6차 반복 56): 서버는 **만들기 전에** 패롯을 깎고, 같은 키가 또
  /// 오면 다시 깎지 않는다(`applyLedger`). 그런데 전에는 부를 때마다 새 uuid를
  /// 만들어, 그 멱등 장치가 아무 일도 하지 않았다.
  ///
  /// 터지는 모양: 호출이 60초(`generateCallTimeout`)에 걸린다 → **서버에서는 이미
  /// 깎였다**(음성까지 만들었을 수도 있다) → 앱에는 실패로 보이고 파일이 없으니
  /// 캐시도 안 맞는다 → 사용자가 다시 누르면 **패롯이 또 깎인다.**
  /// 환전(반복 44)·질문 등록(반복 55)과 같은 꼴이다.
  ///
  /// 그래서 **같은 청**(캐시키가 같다 = 글·언어·목소리·설정이 같다)이면 같은 id를
  /// 다시 보내고, 끝나면 지운다. 몫 사기(`assist_usage_section`)와 같은 꼴이다.
  final Map<String, String> _pendingRequestIds = {};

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
    // 1. 캐시키 생성 (파라미터 조합)
    final cacheKeyData =
        '${text}_${language}_${provider.name}_${voiceId}_${modelId}_${speakingRate}_${pitch}_${elevenLabsSettings?.toJson()}';
    // sha256으로 줄여서 파일명으로 쓴다. 전에는 String.hashCode를 썼는데
    // 그건 32비트라 서로 다른 스크립트가 같은 값이 될 수 있다. 그러면
    // 캐시 히트로 판단해서 **다른 글의 음성**을 돌려준다. 돈을 내고 쓰는
    // 기능이라 조용히 틀리면 안 된다.
    final cacheKey =
        sha256.convert(utf8.encode(cacheKeyData)).toString().substring(0, 32);

    // 패롯을 내고 만든 것이라 시스템이 비우지 않는 곳에 둔다.
    final tempDir = await workDirectory();
    final ext = provider == TtsProviderType.google ? 'mp3' : 'wav';
    final file = File('${tempDir.path}/tts_$cacheKey.$ext');

    // 2. 캐시 히트 검사
    if (await fileHasContent(file)) {
      AppLogger.d('[TTS][Repository] Cache hit cacheKey=$cacheKey');
      return file.path;
    }

    // 3. 캐시 미스: Firebase Functions 호출
    //
    // 서버가 깎기 전에 쓰는 장부 키다. 같은 청을 다시 누르면 같은 값을 보낸다.
    final requestId = serverCharge
        ? (_pendingRequestIds[cacheKey] ??= newLedgerRequestId('tts'))
        : null;
    AppLogger.i(
        '[TTS][Repository] Calling generateTts text_length=${text.length} provider=${provider.name} voiceId=$voiceId modelId=$modelId');
    final callable = _callables.httpsCallable('generateTts');

    try {
      final response = await callable.call({
        'text': text,
        'language': language,
        'provider': provider.name,
        if (voiceId != null) 'voiceId': voiceId,
        if (modelId != null) 'modelId': modelId,
        if (speakingRate != null) 'speakingRate': speakingRate,
        if (pitch != null) 'pitch': pitch,
        if (elevenLabsSettings != null)
          'elevenLabsSettings': elevenLabsSettings.toJson(),
        if (serverCharge) serverChargeField: true,
        if (serverCharge) requestIdField: requestId,
      }).timeout(generateCallTimeout);
      onCharged
          ?.call((response.data[chargedParrotsField] as num?)?.toInt() ?? 0);
      AppLogger.i('[TTS][Repository] generateTts success');

      // 4. 결과 저장
      final String base64Audio = response.data['audioBase64'];
      final bytes = base64Decode(base64Audio);

      // 반쯤 적힌 파일이 남으면 다음에 '이미 만든 음성'으로 읽혀, 패롯을 낸 소리가
      // 잘린 채 나온다('마3', 12-26). 다 적은 뒤에만 그 이름으로 둔다.
      await writeWholeFile(file, (part) => part.writeAsBytes(bytes));
      final size = await file.length();
      AppLogger.i(
          '[TTS][Repository] File saved to ${file.path} (size: $size bytes)');

      // 서버가 받아들였고 파일도 받았다. 같은 id를 다시 쓸 일은 없다.
      _pendingRequestIds.remove(cacheKey);
      return file.path;
    } catch (e) {
      AppLogger.e(
          '[TTS][Repository] Failed to generateTts provider=${provider.name}',
          error: e);
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async {
    final callable = _callables.httpsCallable('listTtsVoices');
    final response = await callable
        .call({'languageCode': languageCode}).timeout(shortCallTimeout);

    final List<dynamic> voices = response.data['voices'];
    return voices.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> listElevenLabsVoices() async {
    final callable = _callables.httpsCallable('listElevenLabsVoices');
    final response = await callable.call().timeout(relayedCallTimeout);

    final List<dynamic> voices = response.data['voices'];
    return voices.map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
