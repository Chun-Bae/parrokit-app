// 기기에 저장하는 키를 모두 나눠 둔다(정리 잡 반복 167).
//
// 앱을 지우거나 폰을 바꾸면 기기 저장(SharedPreferences)은 사라진다. 그래서
// 학습 기록은 백업에 담고(`progressKeyPrefixes`), 내 문장·단어 글은 따로 담는다.
// 그런데 **새 키를 만들 때 그 목록에 넣을지 정하라고 알려 주는 것이 없었다** -
// 빠뜨리면 그 기록만 조용히 백업에서 빠진다(사용자가 2026-12-02 앱을 다시
// 깔려다 겪은 일과 같은 결).
//
// 그래서 `lib/`에서 쓰는 저장 키(`parrokit.….vN`)를 **모두** 아래 넷 중 하나로
// 나눠 둔다. 새 키가 생기면 이 테스트가 깨지고, 어디에 넣을지 정해야 지나간다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/progress_transfer.dart';

/// 내 문장·단어 **글**. 학습 기록과 따로 백업에 담기고(문장·단어 파일),
/// 로그인하면 서버에도 있다.
const _content = {
  'parrokit.my_sentences.v1.',
  'parrokit.my_words.v1.',
};

/// 기기 설정. **일부러** 백업에 안 담는다 - 새 기기에서는 그 기기대로 두는 편이
/// 낫다(`progress_transfer.dart` 머리말). 까닭을 적어 둔다.
const _deviceSettings = {
  // 이 폰에서 서버가 '하나도 없다'고 답한 적이 있는지(손님 눈 목록 38 '테2').
  'parrokit.cloud.confirmed_empty.v1.',
  // 이 폰에서 로그아웃한 사람이 들어왔던 길. 로그인 화면이 보여 준다
  // (손님 눈 목록 37 '에2').
  'parrokit.auth.last_sign_in_way.v1.',
  // 마지막으로 음성을 만든 목소리. 한 번 고르면 다시 남는다(손님 눈 목록 33 '흐2').
  'parrokit.voice.choices.v1.',
  // 끝나지 않은 자동 자막의 요청 id. 이 폰의 파일 경로에 묶여 있어 새 기기에서는
  // 쓸 데가 없다(손님 눈 목록 30 '주2').
  'parrokit.caption.pending_request.v1.',
  // 한 번 본 안내 표시. 새 기기에서 다시 보여도 된다.
  'parrokit.home.phrase_settings_seen.v1.',
  // 첫 문장 고르기를 띄웠는지. 새 기기에서는 문장이 있는지 서버에 물어 가린다.
  'parrokit.home.starter_offered.v1.',
  // 연습 알림 시각·문구. 끈 알림이 새 기기에서 되살아나면 안 된다.
  'parrokit.practice_reminder.chosen.v1.',
  'parrokit.practice_reminder.enabled.v1.',
  'parrokit.practice_reminder.end_hour.v1.',
  'parrokit.practice_reminder.end_minute.v1.',
  'parrokit.practice_reminder.hour.v1.',
  'parrokit.practice_reminder.interval.v1.',
  'parrokit.practice_reminder.line_ids.v1.',
  'parrokit.practice_reminder.lines.v1.',
  'parrokit.practice_reminder.minute.v1.',
  'parrokit.practice_reminder.pick.v1.',
  'parrokit.practice_reminder.words.v1.',
  // 말하기 설정(자동 듣기, 듣기도 세기, 문장 사이 쉬는 시간, 천천히 말하기, 뜻도
  // 읽기).
  'parrokit.speaking.auto_listen.v1.',
  'parrokit.speaking.count_listen.v1.',
  'parrokit.speaking.gap_seconds.v1.',
  'parrokit.speaking.read_meaning.v1.',
  'parrokit.speaking.keep_away.v1.',
  'parrokit.speaking.slow.v1.',
  // 홈의 재생 순서(순서대로·하나 반복·랜덤). 말하기 설정과 같은 기기 취향이다
  // (손님 눈 목록 8 '루', 12-24).
  'parrokit.speaking.play_order.v1.',
  // 홈 앵무새가 마지막에 보인 문장. 새 기기에서는 첫 문장부터 한다(손님 눈 목록
  // 40 '사3', 12-26).
  'parrokit.speaking.last_phrase.v1.',
  // '단어 듣기'에서 마지막에 들은 단어. 새 기기에서는 처음부터 듣는다(손님 눈 목록
  // 49 '으3', 12-27).
  'parrokit.word_listen.last.v1.',
  // 클립마다 보던 자리. 이 기기의 클립 번호에 묶여 있다(손님 눈 목록 40 '자3').
  'parrokit.clip.places.v1.',
};

/// 옛 판이 쓰던 키. **이제 쓰는 곳이 없고 읽기만 한다** - 옛 기기에 남은 것을
/// 계속 보여 주려고. 새로 쌓이지 않으므로 백업 목록에 넣지 않았다.
///
/// 홈 무대의 '문장 추가'는 지금 내 문장 저장소로 들어간다(`addSentenceFlow`).
/// 옛 판에서 이 키에 넣은 문장은 백업에 안 담긴다 - 담으면 백업 내용이
/// 바뀌므로 사용자 몫으로 적어 두었다(`refactor-notes.md` 반복 167).
const _legacyReadOnly = {
  'parrokit.speaking.phrases.v1.',
};

/// 목록에 앞머리만 적은 줄(`  'parrokit.….vN.',`). 백업 목록처럼 **키를 고르는
/// 목록**이지 그 키를 쓰는 자리가 아니다.
final _listEntry = RegExp(r"^\s*'parrokit\.[a-z_.0-9]+',\s*$");

/// `lib/`에서 쓰는 저장 키 앞머리(`parrokit.….vN.`).
///
/// 목록에 적힌 줄은 세지 않는다. 세면 백업 목록 자신이 '쓰는 곳'이 되어, 아무도
/// 안 쓰는 앞머리도 쓰이는 것처럼 지나간다(반복 168에서 알았다).
Set<String> _storedKeyPrefixes() {
  final found = <String>{};
  final pattern = RegExp(r"'(parrokit\.[a-z_]+(?:\.[a-z_]+)*\.v\d+)");
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final code = entity
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .where((line) => !_listEntry.hasMatch(line))
        .join('\n');
    for (final m in pattern.allMatches(code)) {
      found.add('${m.group(1)}.');
    }
  }
  return found;
}

void main() {
  test('저장 키를 모두 나눠 두었다', () {
    final classified = {
      ...progressKeyPrefixes,
      ..._content,
      ..._deviceSettings,
      ..._legacyReadOnly,
    };
    final unclassified = _storedKeyPrefixes().difference(classified);
    expect(unclassified, isEmpty,
        reason: '새 저장 키다. 학습 기록이면 progressKeyPrefixes에 넣어 백업·동기화에 '
            '담고, 기기 설정이면 _deviceSettings에 까닭과 함께 적는다');
  });

  test('한 키가 두 갈래에 들지 않는다', () {
    final groups = [
      progressKeyPrefixes.toSet(),
      _content,
      _deviceSettings,
      _legacyReadOnly,
    ];
    for (var i = 0; i < groups.length; i++) {
      for (var j = i + 1; j < groups.length; j++) {
        expect(groups[i].intersection(groups[j]), isEmpty);
      }
    }
  });

  test('나눠 둔 키는 실제로 쓰이거나, 쓰는 곳이 없다고 적어 둔 것이다', () {
    // 지운 키가 목록에 남아 있으면 같은 이름의 새 키가 검사 없이 지나간다.
    // 백업 목록에는 쓰는 곳이 없는 옛 앞머리 둘이 남아 있다 - 지울지는 **사용자
    // 결정을 기다리는 중**이다(`refactor-notes.md` '남은 결정', 지우기는 승인
    // 필요). 결정이 나면 여기서도 뺀다.
    const orphanOnPurpose = {
      'parrokit.parrot.level_rewards.v1.',
      'parrokit.practice_reward.ledger.v1.',
    };
    final used = _storedKeyPrefixes();
    for (final prefix in {
      ...progressKeyPrefixes,
      ..._content,
      ..._deviceSettings,
      ..._legacyReadOnly,
    }) {
      if (orphanOnPurpose.contains(prefix)) continue;
      expect(used, contains(prefix), reason: '$prefix를 쓰는 곳이 없다');
    }
  });

  test('옛 키는 정말 읽기만 한다', () {
    // 쓰는 곳이 다시 생기면 새로 쌓이는 기록이 된다 - 그때는 백업 목록으로
    // 옮겨야 한다.
    final stage = File(
            'lib/features/home/dashboard/presentation/stage_preview_screen.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    expect(stage, contains('getStringList(phrasesKey)'));
    expect(stage.contains('setStringList(phrasesKey'), isFalse);
    final writers = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file
            .readAsStringSync()
            .contains(RegExp(r'setStringList\([^)]*phrases')))
        .map((file) => file.path)
        .toList();
    expect(writers, isEmpty);
  });

  // 이 검사의 꼴이 살아 있는지(반복 154·155의 교훈).
  test('위 검사가 키를 실제로 찾는다', () {
    final used = _storedKeyPrefixes();
    expect(used, contains('parrokit.parrot.xp.v2.'));
    expect(used, contains('parrokit.practice_reminder.hour.v1.'));
    // 알림 채널 이름(`parrokit.audio`)은 저장 키가 아니라 세지 않는다.
    expect(used.any((p) => p.startsWith('parrokit.audio')), isFalse);
    // 백업 목록에만 있고 아무도 안 쓰는 앞머리는 '쓰는 곳'에 안 든다.
    expect(used, isNot(contains('parrokit.parrot.level_rewards.v1.')));
    expect(_listEntry.hasMatch("  'parrokit.word_reviews.v1.',"), isTrue);
    expect(
        _listEntry.hasMatch(
            "  static const String keyPrefix = 'parrokit.word_reviews.v1.';"),
        isFalse);
  });
}
