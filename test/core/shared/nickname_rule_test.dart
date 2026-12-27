// 이름에 쓸 수 있는 글자와, 보이는 글자가 없는 이름(손님 눈 목록 31 '느2').
//
// 닉네임은 `nicknames/{이름}` 문서로도 쓰인다. '/'가 든 이름은 문서가 될 수 없어
// '닉네임을 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요.'만 되풀이했고, 한글
// 채움 문자만 적은 '투명 닉네임'은 커뮤니티에서 빈칸으로 보였다.
//
// 실행: flutter test test/core/shared/nickname_rule_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/features/auth/nickname_check.dart';

void main() {
  const invisible = [
    '',
    ' ',
    '\u3164',
    '\u3164\u3164',
    '\u200B',
    '\u2800 ',
    '\uFE0F'
  ];

  test('보이는 글자가 없으면 빈 이름이다', () {
    expect(isBlankName(null), isTrue);
    for (final name in invisible) {
      expect(isBlankName(name), isTrue, reason: name.codeUnits.toString());
      expect(nicknameProblem(name), nicknameNeededMessage);
      expect(shownName(name, '알 수 없음'), '알 수 없음');
    }
  });

  test('이모지만 있는 이름, 공백이 낀 이름은 이름이다', () {
    for (final name in [
      '🦜',
      '👨‍👩‍👧‍👦',
      '❤️',
      '홍 길동',
      'Jo',
      '.a',
      '_밑줄_'
    ]) {
      expect(isBlankName(name), isFalse, reason: name);
      expect(nicknameProblem(name), isNull, reason: name);
      expect(shownName(name, '알 수 없음'), name);
    }
  });

  test("'/'와 서버가 못 받는 이름은 까닭을 말한다", () {
    expect(nicknameProblem('김민수/영업팀'), nicknameSlashMessage);
    for (final name in ['.', '..', '__나__']) {
      expect(nicknameProblem(name), nicknameNotAllowedMessage, reason: name);
    }
  });

  test('쓸 수 없는 이름은 서버에 묻지 않고 까닭을 적는다', () async {
    var asked = 0;
    for (final name in ['김/민', '\u3164', '..']) {
      final result = await checkNicknameAvailability(
        nickname: name,
        isAvailable: (_) async {
          asked++;
          return true;
        },
      );
      expect(result.available, isFalse);
      expect(result.message, nicknameProblem(name));
    }
    expect(asked, 0);
  });
}
