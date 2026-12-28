// 태그를 적고 보여 줄 때의 꼴(손님 눈 목록 39 '라3', 12-26).
//
// 사람들은 태그를 '#가족'이나 '카페, 디저트'로 적는다. 적은 그대로 담아서 목록에
// '##가족'으로 나오고, 태그 둘이 하나로 붙었다. 'trip'과 'Trip'도 따로 담겼다.

final RegExp _betweenTags = RegExp(r'[,，、]|\s#+');
final RegExp _betweenHashtags = RegExp(r'[,，、#]');
final RegExp _spaces = RegExp(r'\s+');

/// 태그 칸에 적은 글을 태그로 나눈다. 쉼표와 '#'으로 가른다. 'C#'처럼 낱말에
/// 붙은 '#'은 남긴다.
List<String> typedTags(String text) {
  final hashtags = text.trimLeft().startsWith('#');
  final tags = <String>[];
  for (final part in text.split(hashtags ? _betweenHashtags : _betweenTags)) {
    final tag = part.trim().replaceAll(_spaces, ' ');
    if (tag.isNotEmpty && !hasTag(tags, tag)) tags.add(tag);
  }
  return tags;
}

final RegExp _leadingHash = RegExp(r'^#+\s*');

/// 같은 태그인지 가리고 줄을 세우는 꼴. 대소문자와, 전에 함께 담긴 앞의 '#'을
/// 안 본다.
String tagKey(String tag) => tag.toLowerCase().replaceFirst(_leadingHash, '');

bool sameTag(String a, String b) => tagKey(a) == tagKey(b);

bool hasTag(Iterable<String> tags, String tag) =>
    tags.any((one) => sameTag(one, tag));

/// 클립마다 붙은 태그를 모아 많이 붙인 것부터, 같으면 가나다순으로 늘어놓는다.
/// [sameTag]는 하나로 본다.
List<String> tagsByUse(Iterable<Iterable<String>> tagsOfClips) {
  final names = <String, String>{};
  final uses = <String, int>{};
  for (final tag in tagsOfClips.expand((tags) => tags)) {
    final key = tagKey(tag);
    names.putIfAbsent(key, () => tag);
    uses[key] = (uses[key] ?? 0) + 1;
  }
  final keys = uses.keys.toList()
    ..sort((a, b) => switch (uses[b]!.compareTo(uses[a]!)) {
          0 => a.compareTo(b),
          final byUse => byUse,
        });
  return [for (final key in keys) names[key]!];
}

/// 화면에 적는 태그 이름. 전에 '#'까지 담긴 태그도 '#'을 하나만 붙인다.
String tagLabel(String tag) => tag.startsWith('#') ? tag : '#$tag';

/// 목록 한 줄이나 영상 위에 늘어놓는 태그 수. 나머지는 '+3'으로 적는다.
const int maxShownTags = 4;
