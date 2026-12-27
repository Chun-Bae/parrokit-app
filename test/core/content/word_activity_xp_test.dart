// 단어로 하는 일에 주는 경험치(사용자 요청 2026-12-28).
//
// "단어 게임할 때마다 경험치좀 오르게 하자. 내가 해보니까 안오르는 거같던데.
// 복습할때도 알아요 눌러도 경험치 안오르는 거 같음. 그리고 단어에 예문 채울때도
// 경험치 오르게 해줘."
//
// 실행: flutter test test/core/content/word_activity_xp_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final day = DateTime(2026, 12, 28, 10);

  test('받을 때마다 쌓이고 막대에 알린다', () async {
    final before = parrotXpRevision.value;
    final game = await grantWordActivityXp('a', wordGameXp, now: day);
    final answer = await grantWordActivityXp('a', wordReviewAnswerXp, now: day);
    final fill = await grantWordActivityXp('a', wordExampleFillXp, now: day);
    expect([game.gain, answer.gain, fill.gain], [2, 1, 1]);
    expect(await loadParrotXp('a'), 4);
    expect(parrotXpRevision.value, before + 3);
  });

  test('하루 몫을 넘지 않고, 모자라면 남은 만큼만 준다', () async {
    var total = 0;
    for (var i = 0; i < wordActivityDailyXp; i++) {
      total += (await grantWordActivityXp('a', wordGameXp, now: day)).gain;
    }
    expect(total, wordActivityDailyXp);
    expect((await grantWordActivityXp('a', 1, now: day)).gain, 0);
    expect(await loadParrotXp('a'), wordActivityDailyXp);

    // 몫이 1 남았을 때 2를 바라면 1만 받는다.
    SharedPreferences.setMockInitialValues({});
    for (var i = 0; i < wordActivityDailyXp - 1; i++) {
      await grantWordActivityXp('b', 1, now: day);
    }
    expect((await grantWordActivityXp('b', wordGameXp, now: day)).gain, 1);
  });

  test('날이 바뀌면 몫이 다시 찬다. 계정마다 따로 센다', () async {
    for (var i = 0; i < wordActivityDailyXp; i++) {
      await grantWordActivityXp('a', 1, now: day);
    }
    expect((await grantWordActivityXp('a', 1, now: day)).gain, 0);
    expect((await grantWordActivityXp('b', 1, now: day)).gain, 1);
    final next = day.add(const Duration(days: 1));
    expect((await grantWordActivityXp('a', 1, now: next)).gain, 1);
  });

  test('하루에 한 번 주는 성취와 같은 장부를 써도 서로 지우지 않는다', () async {
    expect(await markFirstWordsToday('a', now: day), isTrue);
    await grantWordActivityXp('a', wordGameXp, now: day);
    expect(await markFirstWordsToday('a', now: day), isFalse);
    expect((await grantWordActivityXp('a', wordGameXp, now: day)).gain, 2);
  });

  test('레벨이 오르면 오른 레벨을 알려 준다', () async {
    // Lv.1에서 Lv.2로 가는 데 15가 든다.
    await addParrotXp('a', baseLevelXp - 1);
    final got = await grantWordActivityXp('a', wordGameXp, now: day);
    expect(got.level, 2);
    expect((await grantWordActivityXp('a', 1, now: day)).level, isNull);
  });

  test('게임 한 판·복습의 맞힌 답·예문 채우기에서 준다', () {
    const dir = 'lib/features/collection/shell/presentation/widgets';
    String code(String file) => File('$dir/$file').readAsStringSync();
    expect(code('word_game_play_sheet.dart'),
        contains('grantWordActivityXp(accountId, wordGameXp)'));
    for (final sheet in [
      'word_game_play_sheet.dart',
      'word_game_typing_sheet.dart',
      'word_game_match_sheet.dart'
    ]) {
      expect(code(sheet), contains('widget.onFinished?.call()'), reason: sheet);
    }
    expect(code('word_collection_preview.dart'),
        contains('if (!redo && known) _earnXp();'));
    for (final sheet in [
      'word_collection_preview.dart',
      'word_edit_sheet.dart'
    ]) {
      expect(code(sheet).replaceAll(RegExp(r'\s+'), ' '),
          contains('grantWordActivityXp(widget.accountId, wordExampleFillXp)'),
          reason: sheet);
    }
  });
}
