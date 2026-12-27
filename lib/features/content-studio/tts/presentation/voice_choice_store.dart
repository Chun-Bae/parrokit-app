import 'dart:convert';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 마지막으로 음성을 만든 목소리를 기억해 두었다가 다음에 그대로 연다(12-26).
///
/// 화면을 나갈 때마다 엔진·언어·목소리가 처음으로 돌아가서, 마음에 드는 목소리를
/// 찾은 사람도 만들 때마다 다시 골라야 했다.
String _key(String accountId) => 'parrokit.voice.choices.v1.$accountId';

String get _learning => learningLanguageFor(AppConfig.homeLanguage).code;

Future<void> saveVoiceChoices(
    String accountId, Map<String, Object?> choices) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(accountId),
        jsonEncode({'learning': _learning, 'choices': choices}));
  } catch (e) {
    AppLogger.e('[TTS] 고른 목소리를 못 남김', error: e);
  }
}

/// 남겨 둔 것. 그 뒤로 배우는 언어를 바꿨으면 언어와 그 언어의 목소리는 뺀다 -
/// 일본어로 바꾼 사람에게 영어 목소리로 열어 주지 않는다.
Future<Map<String, dynamic>?> loadVoiceChoices(String accountId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(accountId));
    if (raw == null) return null;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    final choices = saved['choices'] as Map<String, dynamic>;
    if (saved['learning'] != _learning) {
      choices.remove('language');
      (choices['google'] as Map?)?.remove('voiceId');
    }
    return choices;
  } catch (e) {
    AppLogger.e('[TTS] 고른 목소리를 못 읽음', error: e);
    return null;
  }
}
