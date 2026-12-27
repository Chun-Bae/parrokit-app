class LearningLanguage {
  const LearningLanguage({
    required this.code,
    required this.label,
    required this.nativeLabel,
    required this.flag,
    required this.searchTerms,
  });

  final String code;
  final String label;
  final String nativeLabel;
  final String flag;
  final String searchTerms;
}

const availableLearningLanguages = <LearningLanguage>[
  LearningLanguage(
    code: 'en',
    label: '영어',
    nativeLabel: 'English',
    flag: '🇺🇸',
    searchTerms: '영어 english en 미국',
  ),
  LearningLanguage(
    code: 'ja',
    label: '일본어',
    nativeLabel: '日本語',
    flag: '🇯🇵',
    searchTerms: '일본어 japanese ja 日本語',
  ),
  LearningLanguage(
    code: 'zh',
    label: '중국어',
    nativeLabel: '中文',
    flag: '🇨🇳',
    searchTerms: '중국어 chinese zh 中文',
  ),
];

/// 아는 언어 이름인지(6차 반복 71).
///
/// [learningLanguageFor]는 모르는 이름이 오면 **말없이 첫 언어로** 돌려준다.
/// 저장할 값을 가릴 때는 그 되돌림이 위험하다 - 모르는 이름을 받아 두면
/// 낱말이 어느 탭에도 안 보이고, 첫 언어로 바꿔 버리면 사용자가 고르지도
/// 않은 언어로 옮겨 간다. 그래서 가리기만 하는 것을 따로 둔다.
bool knownLearningLanguage(String label) =>
    availableLearningLanguages.any((language) => language.label == label);

/// 파일에 적힌 언어 이름('English', 'ja')을 앱에서 쓰는 이름으로. 모르면 null.
String? learningLanguageNamed(String name) {
  final wanted = name.trim().toLowerCase();
  for (final language in availableLearningLanguages) {
    if (language.searchTerms.split(' ').contains(wanted)) return language.label;
  }
  return null;
}

LearningLanguage learningLanguageFor(String label) =>
    availableLearningLanguages.firstWhere(
      (language) => language.label == label,
      orElse: () => availableLearningLanguages.first,
    );

/// 담아 둔 문장·단어의 언어들([saved]) 가운데 가장 많은 언어. 하나도 없으면 null,
/// 같으면 [now]를 그대로 둔다.
String? mostSavedLanguage(Iterable<String> saved, {required String now}) {
  final counts = <String, int>{};
  for (final one in saved) {
    counts[one] = (counts[one] ?? 0) + 1;
  }
  String? most = counts.containsKey(now) ? now : null;
  for (final one in availableLearningLanguages) {
    if ((counts[one.label] ?? 0) > (counts[most] ?? 0)) most = one.label;
  }
  return most;
}
