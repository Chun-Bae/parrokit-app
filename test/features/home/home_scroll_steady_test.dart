// 홈을 오르내려도 보던 자리가 튀지 않는다(12-29).
//
// 화면 밖으로 나간 기록 카드는 버려졌다가, 다시 다가가면 '읽는 중' 높이로 새로
// 만들어진 뒤 커졌다. 그만큼 아래가 통째로 밀려, 맨 아래에서 한 번 더 밀면
// 화면이 위로 껑충 뛰었다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/character_dashboard_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// 문장·단어가 다섯씩 있는 사람의 홈. 화면이 작아 위아래로 오르내려야 한다.
  Future<ScrollController> openHome(WidgetTester tester) async {
    StageMemory.forgetAll();
    AppConfig.homeLanguage = '영어';
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
    SharedPreferences.setMockInitialValues({'tip_dialog_auto_shown_v1': true});
    for (var i = 0; i < 5; i++) {
      await MySentenceStore.add('guest',
          language: '영어', text: 'Line number $i.', translation: '줄 $i');
      await SentenceActivityStore.incrementPractice(
          'guest', MySentenceStore.idFor('영어', 'Line number $i.'));
      await MyWordStore.add('guest',
          language: '영어', word: 'word$i', meaning: '뜻 $i');
    }
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light, home: const CharacterDashboardScreen()));
    await settle(tester);
    return tester.widget<ListView>(find.byType(ListView).first).controller!;
  }

  Future<void> toEnd(WidgetTester tester, ScrollController scroll) async {
    while (scroll.offset < scroll.position.maxScrollExtent) {
      scroll.jumpTo(
          (scroll.offset + 200).clamp(0, scroll.position.maxScrollExtent));
      await settle(tester);
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('맨 아래까지 갔다가 올라와도 보던 카드가 제자리다', (tester) async {
    final scroll = await openHome(tester);
    await toEnd(tester, scroll);
    expect(find.text('많이 연습한 문장'), findsOneWidget);

    // 목록 안에서의 자리(화면 자리 + 내린 만큼)는 어디서 봐도 같아야 한다.
    final places = <String, double>{};
    while (scroll.offset > 0) {
      scroll.jumpTo((scroll.offset - 100).clamp(0, double.infinity));
      await settle(tester);
      for (final title in ['학습 캘린더', '내 단어 기록', '내 문장 기록', '학습하기']) {
        final found = find.text(title);
        if (found.evaluate().isEmpty) continue;
        final at = tester.getTopLeft(found).dy + scroll.offset;
        expect(at, moreOrLessEquals(places[title] ??= at, epsilon: 1),
            reason: '$title, ${scroll.offset}');
      }
    }
    expect(places.keys, hasLength(4));
    await close(tester);
  });

  for (final (mode, on, off) in [
    ('듣기', '듣기 모드 켜기', '듣기 모드 끄기'),
    ('따라 말하기', '따라 말하기 모드 켜기', '따라 말하기 모드 끄기'),
  ]) {
    testWidgets('$mode 모드를 켠 채 기록을 보고 와도 켜져 있다', (tester) async {
      final scroll = await openHome(tester);
      await tester.tap(find.byTooltip(on));
      await settle(tester);
      expect(find.byTooltip(off), findsOneWidget);
      await toEnd(tester, scroll);
      scroll.jumpTo(0);
      await settle(tester);
      expect(find.byTooltip(off), findsOneWidget);
      await close(tester);
    });
  }
}
