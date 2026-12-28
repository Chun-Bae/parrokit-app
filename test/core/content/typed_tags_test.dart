// 태그 칸에 적은 글을 어떻게 나누고 보이는지(손님 눈 목록 39 '라3', 12-26).
//
// '#가족'이 '##가족'으로 나오고 '카페, 디저트'가 태그 하나로 담겼다.
//
// 실행: flutter test test/core/content/typed_tags_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/typed_tags.dart';

void main() {
  test('쉼표와 #으로 나눈다', () {
    for (final (typed, want) in [
      ('여행', ['여행']),
      (' 제주  여행 ', ['제주 여행']),
      ('#가족', ['가족']),
      ('# 가족', ['가족']),
      ('##가족', ['가족']),
      ('카페, 디저트', ['카페', '디저트']),
      ('카페，디저트、빵', ['카페', '디저트', '빵']),
      ('#가족 #여행', ['가족', '여행']),
      ('#가족#여행', ['가족', '여행']),
      ('가족 #여행', ['가족', '여행']),
      ('trip, Trip', ['trip']),
      ('C#', ['C#']),
      ('C#, F# 강의', ['C#', 'F# 강의']),
      (' , #', <String>[]),
      ('', <String>[]),
    ]) {
      expect(typedTags(typed), want, reason: "'$typed'");
    }
  });

  test('이름 앞에 #은 하나만 붙인다', () {
    expect(tagLabel('가족'), '#가족');
    expect(tagLabel('#가족'), '#가족');
  });

  test('대소문자나 앞의 #만 다르면 같은 태그다', () {
    expect(hasTag(['Trip'], 'trip'), isTrue);
    expect(hasTag(['#가족'], '가족'), isTrue);
    expect(hasTag(['Trip'], 'trips'), isFalse);
  });

  test('붙여 둔 태그는 많이 붙인 것부터, 같으면 가나다순이고 겹치지 않는다', () {
    expect(
        tagsByUse([
          ['드라마', 'TOEIC'],
          ['toeic', '가족'],
          ['#토익'],
          <String>[],
        ]),
        ['TOEIC', '가족', '드라마', '#토익']);
    expect(tagsByUse(const []), isEmpty);
  });
}
