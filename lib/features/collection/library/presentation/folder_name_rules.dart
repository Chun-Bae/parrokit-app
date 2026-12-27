/// 폴더 이름 규칙과, 만들 수 없을 때의 까닭(5차 316).
///
/// 전에는 이름이 비었거나 바뀐 것이 없으면 '만들기'가 흐리게 꺼지기만 했다.
/// 눌러도 아무 일이 없어서 무엇이 모자란지 알 수 없었다.
///
/// [taken]은 같은 자리에 이미 있는 폴더 이름들. 전에는 창이 닫힌 뒤에야 '이미
/// 있어요'가 떠서 적은 이름이 사라졌고, 'QA'가 있는데 'qa'가 또 만들어졌다
/// (손님 눈 목록 38 '헤2', 12-26 에뮬레이터).
String? folderNameBlockedReason(
  String name, {
  bool renaming = false,
  String? initialName,
  Iterable<String> taken = const [],
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '폴더 이름을 적어 주세요.';
  if (name.contains('/')) return "폴더 이름에 '/'는 쓸 수 없어요.";
  if (renaming && trimmed == (initialName ?? '')) {
    return '이름이 그대로예요. 바꿀 이름을 적어 주세요.';
  }
  final key = trimmed.toLowerCase();
  for (final other in taken) {
    // 자기 이름의 대소문자만 고치는 것은 된다.
    if (renaming && other == initialName) continue;
    if (other.toLowerCase() == key) return "'$other' 폴더가 이미 있어요.";
  }
  return null;
}
