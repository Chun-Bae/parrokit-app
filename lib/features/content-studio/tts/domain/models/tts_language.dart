import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/text_language.dart';

class TtsLanguage {
  final String mlKitCode;
  final String ttsCode;
  final String displayName;

  /// 보이스 미리듣기에 사용하는 짧은 예문.
  final String previewText;

  /// '영어 (en-US)'에서 이름만.
  String get name => displayName.split(' (').first;

  const TtsLanguage({
    required this.mlKitCode,
    required this.ttsCode,
    required this.displayName,
    required this.previewText,
  });
}

const List<TtsLanguage> supportedTtsLanguages = [
  TtsLanguage(
    mlKitCode: 'ko',
    ttsCode: 'ko-KR',
    displayName: '한국어 (ko-KR)',
    previewText: '안녕하세요, 만나서 반가워요.',
  ),
  TtsLanguage(
    mlKitCode: 'en',
    ttsCode: 'en-US',
    displayName: '영어 (en-US)',
    previewText: 'Hello, nice to meet you.',
  ),
  TtsLanguage(
    mlKitCode: 'ja',
    ttsCode: 'ja-JP',
    displayName: '일본어 (ja-JP)',
    previewText: 'こんにちは、はじめまして。',
  ),
  TtsLanguage(
    mlKitCode: 'zh',
    ttsCode: 'cmn-CN',
    displayName: '중국어 (cmn-CN)',
    previewText: '你好，很高兴认识你。',
  ),
  TtsLanguage(
    mlKitCode: 'es',
    ttsCode: 'es-ES',
    displayName: '스페인어 (es-ES)',
    previewText: 'Hola, encantado de conocerte.',
  ),
  TtsLanguage(
    mlKitCode: 'fr',
    ttsCode: 'fr-FR',
    displayName: '프랑스어 (fr-FR)',
    previewText: 'Bonjour, ravi de vous rencontrer.',
  ),
  TtsLanguage(
    mlKitCode: 'de',
    ttsCode: 'de-DE',
    displayName: '독일어 (de-DE)',
    previewText: 'Hallo, schön dich kennenzulernen.',
  ),
];

TtsLanguage? getLanguageByMlKitCode(String code) {
  try {
    return supportedTtsLanguages.firstWhere((lang) => lang.mlKitCode == code);
  } catch (e) {
    return null;
  }
}

/// 저장된 코드의 언어. 모르는 코드면 첫 언어(한국어).
///
/// 전에는 `firstWhere`가 못 찾아 던지는 것을 `catch`로 받아 기본값을 줬다
/// (정리 잡 반복 455). 찾지 못한 것은 오류가 아니라 흔한 갈래라 그렇게 적는다.
TtsLanguage getLanguageByTtsCode(String code) =>
    supportedTtsLanguages.where((lang) => lang.ttsCode == code).firstOrNull ??
    supportedTtsLanguages.first;

/// [text]가 [ttsCode] 목소리로 읽을 글이 아닌 것이 분명할 때, 그 글의 언어들.
/// 맞거나 잘 모르겠으면 비어 있다(12-26).
///
/// 영어 목소리로 한국어 글을 만들면 패롯은 들고 소리는 못 쓴다. 로마자 글은
/// 영어·스페인어·프랑스어·독일어를 글자로 가릴 수 없어, 그 가운데 하나를 골라
/// 두었으면 그대로 둔다.
List<TtsLanguage> ttsLanguagesFor(String text, {required String ttsCode}) {
  final n = countLetters(text);
  final cjk = n.kana + n.han;
  final fits = n.hangul > cjk + n.latin
      ? const ['ko']
      : cjk > n.hangul + n.latin
          ? (n.kana > 0 ? const ['ja'] : const ['zh', 'ja'])
          : n.latin > 2 && n.latin > n.hangul + cjk
              ? const ['en', 'es', 'fr', 'de']
              : const <String>[];
  if (fits.isEmpty || fits.contains(getLanguageByTtsCode(ttsCode).mlKitCode)) {
    return const [];
  }
  return [
    for (final code in fits.first == 'en' ? const ['en'] : fits)
      supportedTtsLanguages.firstWhere((l) => l.mlKitCode == code),
  ];
}

/// 음성 만들기를 열었을 때 처음 고를 언어(5차 360).
///
/// 전에는 한국어였다. 이 앱에서 음성을 만드는 까닭은 대개 배우는 말(영어 등)을
/// 들으려는 것이라, 홈·보관함에서 고른 학습 언어로 맞춘다(12-23, 그전에는 늘
/// 영어였다). 짝이 없으면 한국어.
String get defaultTtsLanguageCode {
  final learning = learningLanguageFor(AppConfig.homeLanguage).code;
  for (final language in supportedTtsLanguages) {
    if (language.mlKitCode == learning) return language.ttsCode;
  }
  return supportedTtsLanguages.first.ttsCode;
}
