/// Standard/WaveNet 실원가(100만자당 $4) 기준 94% 마진에 맞춘 글자수.
const int googleTtsCharsPerParrot = 100;

/// 고를 수 있는 구글 목소리의 등급과 화면에서 부르는 이름. 앞선 것부터 보인다.
///
/// 두 등급만 쓴다. 단가가 같고(100만자당 $4), Neural2·Chirp3·Studio 같은
/// 비싼 등급은 빼서 원가를 짐작할 수 있게 둔다. 전에는 등급부터 고르게 하고
/// '딥러닝 음성' 같은 설명을 붙였는데, 값이 같으니 고를 것은 목소리뿐이다.
const googleVoiceTiers = <String, String>{
  'Wavenet': '자연스러운 목소리',
  'Standard': '또렷한 목소리',
};

/// 구글 목소리 이름(`<언어>-<등급>-<글자>`)의 등급. 이름 꼴이 아니면 빈 글.
String googleVoiceTier(String voiceId) {
  final parts = voiceId.split('-');
  return parts.length < 2 ? '' : parts[parts.length - 2];
}

/// Google TTS `ssmlGender` 값을 사용자 표시용 라벨로 변환합니다.
String googleGenderLabel(String? ssmlGender) {
  switch (ssmlGender) {
    case 'MALE':
      return '남성';
    case 'FEMALE':
      return '여성';
    default:
      return '중립';
  }
}

/// 목소리 이름을 사람이 알아볼 수 있게 적는다(5차 412, 사용자 요청).
///
/// 전에는 고르는 목록이 '목소리 1, 목소리 2…'였고, 고른 뒤 화면에는
/// `en-US-Wavenet-A`가 그대로 떴다. 둘 다 무엇인지 알 수 없는 이름이다.
/// 구글 목소리 id는 `<언어>-<등급>-<글자>` 꼴이라 끝 글자가 목소리를
/// 가른다. 성별과 그 글자로 부른다('여성 A').
String googleVoiceLabel(String voiceId, {String? ssmlGender}) {
  final id = voiceId.trim();
  if (id.isEmpty) return '기본 목소리';
  final tail = id.split('-').last;
  if (ssmlGender == null || ssmlGender.isEmpty) return tail;
  return '${googleGenderLabel(ssmlGender)} $tail';
}

/// 목소리를 안 골라도 서버가 그 언어의 기본 목소리를 아는지
/// (functions/src/ttsVoice.ts의 `defaultGoogleVoice`).
bool serverKnowsDefaultVoice(String language) =>
    const {'en-US', 'ko-KR', 'ja-JP'}.contains(language);

/// 목소리를 안 골랐을 때 쓸 목소리. 받아 둔 목록 [voices]에 그 언어의 것이
/// 없으면 null(그때는 서버의 기본 목소리다).
///
/// 두 등급의 값이 같으니 더 자연스러운 WaveNet부터 찾는다. 전에는 기계음이 도는
/// Standard가 기본이라, 고르기 창을 안 여는 사람은 늘 덜 좋은 소리를 들었다.
///
/// 서버는 영어·한국어·일본어만 기본 목소리를 알고, 나머지 언어에는 영어 목소리
/// 이름을 붙여 보냈다. 구글은 언어와 이름이 다르면 거절하므로, 중국어를 배우는
/// 사람은 '기본 목소리'로는 한 번도 만들 수 없었다(12-26).
String? defaultGoogleVoice(
  String language,
  List<Map<String, dynamic>> voices,
) {
  final names = [
    for (final voice in voices)
      if (voice['name'] case final String name
          when name.startsWith('$language-'))
        name,
  ]..sort();
  for (final tier in googleVoiceTiers.keys) {
    for (final name in names) {
      if (googleVoiceTier(name) == tier) return name;
    }
  }
  return null;
}
