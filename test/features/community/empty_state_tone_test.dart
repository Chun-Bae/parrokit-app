// 화면 말투를 '~어요'로 맞춘다(5차 UX 점검).
//
// 빈 화면과 확인 창은 사용자가 흔히 만나는 자리인데 '~습니다'가 섞여 있었다.
// 글만 바뀌므로 파일을 읽어 확인한다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// 사용자가 자주 만나는 화면들. 여기에는 '~습니다/~습니까'가 없어야 한다.
const _screens = [
  'lib/features/community/vote/presentation/vote_screen.dart',
  'lib/features/community/question/presentation/question_screen.dart',
  'lib/features/settings/more/presentation/sections/logout_section.dart',
  'lib/features/settings/more/presentation/sections/delete_account_section.dart',
  'lib/features/settings/more/presentation/profile_edit_screen.dart',
  'lib/features/auth/sign-up/sign_up_screen.dart',
  'lib/features/auth/onboarding/onboarding_screen.dart',
];

/// 화면에 보이는 글의 격식체. 스튜디오 쪽 가드와 같은 그물을 쓴다
/// (`studio_tone_test`의 `_formal`) — 전에는 이 파일만 `습니다|습니까`로
/// 좁아서 **'환영합니다'를 못 잡았다**(정리 잡 반복 131).
final _formal = RegExp(r"'[^']*(습니다|습니까|합니다|입니다|됩니다|립니다)[^']*'");

/// 화면 글귀가 아니라고 재 본 것. **까닭을 적어 둔다**
/// (`audio_focus_guard_test` 꼴).
///
/// 글 하나씩 뺀다(파일째로 빼지 않는다) — 그 파일의 **다른 글은 그대로
/// 지킨다.** 다만 같은 글을 다른 자리에 또 쓰는 것은 이 가드가 못 잡는다.
/// 지운 댓글 글귀는 `deleted_comment_content_test`가 '한 곳에서만 꺼낸다'로
/// 따로 지킨다(반복 99).
const _notScreenText = {
  // 서버에 적어 두는 값이다. 화면에는 `deletedCommentText`('지운 댓글이에요.')가
  // 뜬다(반복 99). 이미 서버에 쌓여 있어 바꾸면 옛 댓글과 어긋난다.
  "'이 댓글은 삭제된 댓글입니다.'",
  // 온보딩 첫 줄 '환영합니다! 🎉'도 여기 있었다(정리 잡 반복 131). 그 인사를
  // 뺐으므로 예외도 뺀다(군더더기 덜기, 12-28).
};

/// 개발자용 예외는 화면 글귀가 아니다. 여러 줄로 쓴 `throw`도 뺀다.
///
/// 다만 **짧은 한국어 예외는 `userErrorMessage`를 지나 사람에게 보인다** —
/// 그 수는 `test/qa/thrown_message_tone_test.dart`가 따로 못 박아 둔다
/// (정리 잡 반복 130).
List<String> _screenLines(File file) {
  final lines = file.readAsLinesSync();
  final kept = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('//')) continue;
    if (line.contains('throw ') ||
        line.contains('ArgumentError') ||
        line.contains('StateError')) {
      continue;
    }
    // 앞 줄이 `throw Exception(`으로 끝나면 이 줄은 그 예외의 글이다.
    final previous = i == 0 ? '' : lines[i - 1];
    if (previous.contains('throw ') && previous.trimRight().endsWith('(')) {
      continue;
    }
    kept.add(line);
  }
  return kept;
}

void main() {
  // 전에는 **화면 여덟 개만** 봤다(아래 `_screens`). 그래서 같은 말투 문제가
  // 아홉째 화면에 생기면 지나갔다. 이제 **lib 전체**를 본다(반복 101·122·130).
  test("화면 글에 '~습니다' 말투가 없다", () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      for (final line in _screenLines(entity)) {
        for (final match in _formal.allMatches(line)) {
          final text = match.group(0)!;
          if (_notScreenText.contains(text)) continue;
          offenders.add('${entity.path}: $text');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: "화면 글은 '~어요' 말투로 적는다:\n${offenders.join('\n')}");
  });

  // 위 테스트가 lib 전체를 보지만, 사용자가 자주 만나는 여덟 화면은 **이름으로
  // 도 적어 둔다** — 파일이 사라지거나 옮겨지면 여기서 먼저 알게 된다.
  test('자주 만나는 여덟 화면이 그대로 있다', () {
    for (final path in _screens) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('질문 빈 화면은 거르개에 따라 다른 말을 한다', () {
    final code = _code(
        'lib/features/community/question/presentation/question_screen.dart');
    expect(code, contains("'아직 질문이 없어요.'"));
    expect(code, contains("'고른 조건에 맞는 질문이 없어요.'"));
    // 그 밑의 설명 줄은 뺐다(12-28). 조건 칩과 '질문하기' 단추가 옆에 있다.
    expect(code, isNot(contains('첫 질문을 올려 보세요')));
    expect(code, isNot(contains('다른 조건을 골라 보거나')));
  });

  // 게시판만 거른 사실을 무시했다(5차 493). '꿀팁'으로 걸러 비었을 때도
  // '아직 올라온 글이 없어요'라고 해서, 게시판에 글이 있는데 없다고 했다.
  test('게시판 빈 화면도 거르개에 따라 다른 말을 한다', () {
    final code =
        _code('lib/features/community/board/presentation/board_screen.dart');
    expect(code, contains("'아직 올라온 글이 없어요.'"));
    expect(code, contains("'고른 갈래에 맞는 글이 없어요.'"));
    // 그 밑의 설명 줄은 뺐다(12-28). 갈래 칩과 '글쓰기' 단추가 옆에 있다.
    expect(code, isNot(contains('첫 글을 남겨 보세요')));
    expect(code, isNot(contains('다른 갈래를 골라 보거나')));
    // 고른 갈래가 '전체'인지로 갈린다.
    expect(code, contains('CommunityFilters.defaultBoard'));
  });

  test('투표 빈 화면 셋이 모두 같은 말투다', () {
    final code =
        _code('lib/features/community/vote/presentation/vote_screen.dart');
    expect(code, contains("'진행 중인 투표가 없어요.'"));
    expect(code, contains("'참여한 투표가 없어요.'"));
    expect(code, contains("'마감된 투표가 없어요.'"));
  });

  test('탈퇴 창은 되돌릴 수 없다는 것을 그대로 알린다', () {
    final code = _code(
        'lib/features/settings/more/presentation/sections/delete_account_section.dart');
    expect(code, contains('되돌릴 수 없어요'));
    expect(code, contains('정말 탈퇴할까요?'));
  });
}
