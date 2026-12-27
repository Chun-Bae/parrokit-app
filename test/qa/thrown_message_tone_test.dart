// **던진 말도 사람에게 간다**(정리 잡 반복 130).
//
// 말투 가드 둘(`empty_state_tone_test`·`studio_tone_test`)은 `throw` 줄을
// **일부러 뺀다** — '개발자용 예외 메시지(throw)는 화면에 그대로 뜨지
// 않으므로 뺀다'고 적혀 있다. **그 전제가 틀렸다.**
//
// `userErrorMessage`(`lib/core/shared/utils/user_error_message.dart`)는
// **한글이 있고 짧고 경로가 없는 글을 '앱이 적어 둔 까닭'으로 보고 그대로
// 보여 준다**(반복 119에서 재 보고 알았고, 반복 120에서 '클립을 찾을 수
// 없습니다.'가 실제로 그 길을 지나는 것을 묶었다).
//
// 그래서 던진 말 중 그 규칙을 지나는 것은 **화면 글귀와 같다.** 말투를 고치는
// 것은 **글귀를 바꾸는 일**이라 정리 잡이 하지 않는다 — 수를 못 박아 두고
// `refactor-notes.md`에 목록을 적어, 사용자가 정하게 한다.
//
// 실행: flutter test test/qa/thrown_message_tone_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';

final _thrown =
    RegExp(r"throw\s+(?:Exception|StateError|ArgumentError)\('([^']+)'");
final _hangul = RegExp(r'[가-힣]');
final _formal = RegExp(r'(습니다|습니까|합니다|입니다|됩니다|립니다)');

/// `userErrorMessage`가 **그대로 보여 주는** 글만 남긴다(그 함수와 같은 규칙).
bool _reachesPerson(String raw) {
  final text = raw
      .replaceFirst(
          RegExp(r'^(Exception|Bad state|Invalid argument\(s\)): ?'), '')
      .trim();
  if (!_hangul.hasMatch(text)) return false;
  if (text.contains('/') || text.length > 80) return false;
  // `$e`가 섞인 글은 길어지거나 영어가 붙어 fallback으로 바뀐다.
  if (text.contains(r'$')) return false;
  return true;
}

List<({String path, int line, String text})> _userVisibleThrows() {
  final found = <({String path, int line, String text})>[];
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final lines = entity.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.startsWith('//')) continue;
      for (final match in _thrown.allMatches(line)) {
        final text = match.group(1)!;
        if (!_reachesPerson(text)) continue;
        found.add((path: entity.path, line: i + 1, text: text));
      }
    }
  }
  return found;
}

void main() {
  // 규칙을 말로만 적지 않고 실제로 지나가게 해 본다.
  test('던진 한국어 짧은 말은 그대로 사람에게 간다', () {
    expect(userErrorMessage(StateError('클립을 찾을 수 없습니다.'), fallback: '대신 쓰는 말'),
        '클립을 찾을 수 없습니다.');
    // 영어·경로·긴 글은 대신 쓰는 말로 바뀐다.
    expect(userErrorMessage(StateError('clip not found'), fallback: '대신 쓰는 말'),
        '대신 쓰는 말');
    expect(
        userErrorMessage(StateError('/tmp/a.mp4 를 찾을 수 없습니다.'),
            fallback: '대신 쓰는 말'),
        '대신 쓰는 말');
  });

  test('사람에게 보일 던진 말의 수를 못 박아 둔다', () {
    final visible = _userVisibleThrows();
    // 새로 생기면 이 수가 달라진다. 그때 **'~어요' 말투로** 적고 이 수를
    // 고친다. 줄어드는 것은 좋은 일이니 그때도 고친다.
    // 49 → 48: 차단 usecase의 '자기 자신은 차단할 수 없습니다.'가 두 갈래에
    // 따로 있던 것을 한 곳으로 모았다(정리 잡 반복 294). 격식체 수도 하나 준다.
    // 48 → 47: '로컬 파일을 찾을 수 없습니다.'가 '이 기기에 영상 파일이 없어요.'를
    // 든 `MissingClipFileError`로 바뀌었다(손님 눈 목록 29 '부2').
    // 47 → 43: 알림 저장소가 오류를 다른 말로 바꿔 던지던 넷을 없앴다. 화면은
    // `notificationErrorText`의 말을 쓴다(손님 눈 목록 31 '후2').
    // 43 → 42: '파일을 저장하지 못했어요.'를 없앴다. 저장 공간이 모자라면 그
    // 까닭을 말한다(손님 눈 목록 39 '마3').
    expect(visible.length, 42,
        reason: '던진 말이 늘거나 줄었다. 새로 적는 말은 화면 글귀와 같은 말투로:\n'
            '${visible.map((e) => '${e.path}:${e.line} ${e.text}').join('\n')}');
  });

  test('그중 격식체가 몇 개인지 못 박아 둔다', () {
    final formal =
        _userVisibleThrows().where((e) => _formal.hasMatch(e.text)).toList();
    // 38개가 '~습니다/~합니다'다. **고치는 것은 글귀를 바꾸는 일이라 사용자
    // 몫**이고(refactor-notes.md 반복 130에 목록이 있다), 이 수가 **늘면**
    // 새로 적은 말이 앱 말투와 어긋난 것이다.
    expect(formal.length, lessThanOrEqualTo(38),
        reason: '격식체로 적은 던진 말이 늘었다. 앱 말투는 ~어요다:\n'
            '${formal.map((e) => '${e.path}:${e.line} ${e.text}').join('\n')}');
  });

  // 말투 가드 둘이 throw를 빼는 것은 **알고 있는 구멍**이다. 그 사실이 코드에
  // 남아 있는지 본다 — 누가 'throw는 안 보인다'고 믿고 고치려 들 때를 위해.
  test('말투 가드 둘이 throw를 빼는 것을 적어 둔다', () {
    final studio = File('test/features/content_studio/studio_tone_test.dart')
        .readAsStringSync();
    expect(studio, contains("!line.contains('throw ')"));
    expect(studio, contains('개발자용 예외'),
        reason: '그 전제가 틀렸다는 것을 thrown_message_tone_test가 적어 둔다');
  });
}
