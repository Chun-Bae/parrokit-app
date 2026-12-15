// 게임 화면의 글이 제 바탕 위에서 또렷한지(2026-12-11).
//
// 색은 눈으로 보면 '괜찮다'고 넘어가기 쉽다. 틀린 글자를 짚으려고 옅은 빨강
// 위에 빨간 글자를 두고 또렷하다고 봤는데, 재 보니 대비가 3.5였다. 여기서는
// 게임 화면을 상태마다 띄워 **모든 글 조각**의 색과 그 뒤 바탕의 대비를
// 밝은·어두운 테마 둘 다에서 잰다. 본문 글은 4.5, 큰 글과 아이콘은 3을 넘어야
// 한다(WCAG AA).
//
// 재지 않는 것: 꺼진 단추(흐린 것이 맞다), 입력 칸의 안내 글, 숨은 글.
// 지금 못 미치는 것은 `_known`에 까닭과 함께 둔다. 고쳐지면 이 테스트가 그
// 줄을 지우라고 알려 준다.
//
// 실행: flutter test test/features/collection/word_game_contrast_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 지금 기준에 못 미치는 것: (테마, 무엇) → 까닭. 게임 밖에서 정해진 색이라
/// 여기서 고치지 않은 것들이다.
// 성공 색(#16A34A, 흰 바탕 3.3)과 어두운 화면의 글자 단추 파랑(#0064FF, 3.9)은
// 2026-12-14에 고쳤다(사용자 결정): 성공 색은 #15803D, 어두운 화면의 글로 된
// 단추는 밝은 파랑(#3C8DFF)이다.
const _known = <(String, String), String>{};

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0')}';

/// 아이콘 글꼴의 글자(쓰는 사람 영역)인지.
bool _isIcon(String text) => text.runes.every((r) => r >= 0xE000);

/// 한 글 조각을 잰 것.
class _Measured {
  _Measured(this.what, this.ratio, this.need, this.detail, this.color,
      {required this.inButton});

  /// 글에 준 색 그대로(투명도·바탕을 섞기 전).
  final Color color;

  /// 단추의 글인지. 단추 글의 색은 앱 테마가 정한다.
  final bool inButton;

  /// 못 미칠 때 `_known`에서 찾는 이름: 글 그대로, 또는 '글자 단추'.
  final String what;
  final double ratio;
  final double need;
  final String detail;

  bool get fails => ratio < need;
}

/// 지금 화면의 글 조각을 모두 잰다. [under]는 맨 아래 바탕이다.
List<_Measured> _measure(WidgetTester tester, Color under, String inputHint) {
  final out = <_Measured>[];
  for (final element in find.byType(RichText).evaluate()) {
    final rich = element.widget as RichText;
    final spans = <(String, TextStyle?)>[];
    void walk(InlineSpan span, TextStyle? parent) {
      if (span is! TextSpan) return;
      final style = parent == null ? span.style : parent.merge(span.style);
      if ((span.text ?? '').trim().isNotEmpty) {
        spans.add((span.text!.trim(), style));
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    walk(rich.text, null);
    if (spans.isEmpty) continue;

    // 위로 올라가며 뒤에 깔린 색과 투명도를 모은다.
    var opacity = 1.0;
    var hidden = false;
    var disabled = false;
    var textButton = false;
    var inButton = false;
    final layers = <Color>[];
    element.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      final fade = switch (widget) {
        Opacity() => widget.opacity,
        FadeTransition() => widget.opacity.value,
        _ => null,
      };
      if (fade != null) {
        opacity *= fade;
        for (var i = 0; i < layers.length; i++) {
          layers[i] = layers[i].withValues(alpha: layers[i].a * fade);
        }
      }
      if (widget is Offstage && widget.offstage) hidden = true;
      if (widget is ButtonStyleButton) {
        // 글이 든 단추만 친다. 아이콘 단추의 색은 게임이 직접 준다.
        if (widget is TextButton ||
            widget is OutlinedButton ||
            widget is FilledButton ||
            widget is ElevatedButton) {
          inButton = true;
        }
        if (!widget.enabled) disabled = true;
        if (widget is TextButton || widget is OutlinedButton) textButton = true;
      }
      if (widget is IconButton && widget.onPressed == null) disabled = true;
      final color = switch (widget) {
        ColoredBox() => widget.color,
        DecoratedBox(decoration: final BoxDecoration box) => box.color,
        Material(type: != MaterialType.transparency) => widget.color,
        _ => null,
      };
      if (color != null && color.a > 0) {
        layers.add(color);
        if (color.a > 0.999) return false;
      }
      return true;
    });
    if (hidden || disabled || opacity < 0.05) continue;

    var behind = under;
    for (final layer in layers.reversed) {
      behind = Color.alphaBlend(layer, behind);
    }
    for (final (text, style) in spans) {
      final color = style?.color;
      if (color == null || text == inputHint) continue;
      final spanBehind = style?.backgroundColor == null
          ? behind
          : Color.alphaBlend(style!.backgroundColor!, behind);
      final shown = Color.alphaBlend(
          color.withValues(alpha: color.a * opacity), spanBehind);
      final size = style?.fontSize ?? 0;
      final weight = style?.fontWeight?.value ?? 400;
      final large = size >= 24 || (size >= 18.5 && weight >= 700);
      out.add(_Measured(
        textButton ? '글자 단추' : text,
        _contrast(shown, spanBehind),
        large || _isIcon(text) ? 3.0 : 4.5,
        '"$text" 글 ${_hex(shown)} 바탕 ${_hex(spanBehind)} '
        '크기 ${size.round()} 굵기 $weight',
        color,
        inButton: inButton,
      ));
    }
  }
  return out;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const inputHint = '단어를 적어요';
  final cards = [
    for (var i = 0; i < 6; i++) ...[
      WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
      WordMatchCard(wordId: 'w$i', text: '뜻$i', isWord: false),
    ],
  ];
  final questions = [
    for (var i = 0; i < 3; i++)
      WordGameQuestion(
          wordId: 'w$i',
          prompt: 'I $wordGameBlank word$i here.',
          hint: '여기 해석 $i',
          choices: const ['뜻0', '뜻1', '뜻2', '뜻3'],
          answerIndex: 0,
          say: 'word$i',
          reveal: 'I like word here.'),
  ];
  final typing = [
    for (var i = 0; i < 3; i++)
      WordTypingQuestion(
          wordId: 'w$i',
          prompt: '뜻$i',
          answer: 'nervous$i',
          say: 'word$i',
          hint: '발음 $i'),
  ];
  List<MyWord> words(int n) => [
        for (var i = 0; i < n; i++)
          MyWord(
              id: 'w$i',
              language: '영어',
              word: 'word$i',
              meaning: '뜻$i',
              example: 'I like word$i here.'),
      ];

  for (final (name, theme) in [
    ('밝은', AppTheme.light),
    ('어두운', AppTheme.dark),
  ]) {
    testWidgets('$name 화면: 게임 화면의 글이 제 바탕 위에서 또렷하다', (tester) async {
      tester.view.physicalSize = const Size(440, 956);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // 게임 시트의 바탕은 테마의 surface다.
      final surface = theme.colorScheme.surface;
      final problems = <String>[];
      final stillFailing = <(String, String)>{};
      var measured = 0;

      void check(String scene) {
        for (final m in _measure(tester, surface, inputHint)) {
          measured++;
          // 테마의 colorScheme.primary는 어두운 화면에서도 밝은 화면용 파랑이다.
          // 게임이 고르는 파란 글·아이콘은 테마에 맞춘 색(tokens.primary)을 쓴다.
          if (theme.brightness == Brightness.dark &&
              !m.inButton &&
              m.color == AppColors.primary) {
            problems.add('$scene: 어두운 화면에 밝은 화면용 파랑 ${m.detail}');
          }
          if (!m.fails) continue;
          final key = (name, m.what);
          if (_known.containsKey(key)) {
            stillFailing.add(key);
          } else {
            problems.add('$scene: 대비 ${m.ratio.toStringAsFixed(2)}'
                '(기준 ${m.need}) ${m.detail}');
          }
        }
      }

      Future<void> show(Widget child) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            home: Scaffold(body: Material(color: surface, child: child))));
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
      }

      Future<void> type(String text) async {
        await tester.enterText(
            find.byKey(const ValueKey('word-game-input')), text);
        await tester.pumpAndSettle();
      }

      // 고르는 게임
      await show(WordGamePlaySheet(
          title: '예문 빈칸 채우기', questions: questions, language: '영어'));
      check('고르기 처음');
      await tapKey('word-game-choice-0');
      check('고르기 맞음');
      await tapKey('word-game-next');
      await tapKey('word-game-choice-2');
      check('고르기 틀림');
      await tapKey('word-game-next');
      await tapKey('word-game-choice-1');
      await tapKey('word-game-next');
      check('고르기 결과');

      // 쓰는 게임
      await show(WordTypingSheet(
          title: '스펠링 쓰기',
          questions: typing,
          inputHint: inputHint,
          language: '영어'));
      check('쓰기 처음');
      await tapKey('word-game-hint-button');
      check('쓰기 힌트');
      await type('nervos0');
      check('쓰기 적는 중');
      await tapKey('word-game-next');
      check('쓰기 틀림(틀린 글자 짚음)');
      await tapKey('word-game-next');
      await type('nervous1');
      await tapKey('word-game-next');
      check('쓰기 맞음');
      await tapKey('word-game-next');
      await tapKey('word-game-give-up');
      await tapKey('word-game-next');
      check('쓰기 결과');

      // 짝 맞추기
      await show(
          WordMatchSheet(title: '카드 짝 맞추기', cards: cards, bestSeconds: 30));
      check('짝 처음');
      await tapKey('word-match-card-0');
      check('짝 하나 고름');
      // 고른 카드의 테두리도 테마에 맞춘 파랑이다.
      final card = find.byKey(const ValueKey('word-match-card-0'));
      final box = tester.widget<Container>(
          find.descendant(of: card, matching: find.byType(Container)).first);
      expect(((box.decoration! as BoxDecoration).border! as Border).top.color,
          tester.element(card).tokens.primary);
      await tapKey('word-match-card-1');
      check('짝 맞음');
      await tapKey('word-match-card-2');
      await tester.tap(find.byKey(const ValueKey('word-match-card-5')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      check('짝 틀림');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      for (final (a, b) in [(2, 3), (4, 5), (6, 7), (8, 9), (10, 11)]) {
        await tapKey('word-match-card-$a');
        await tapKey('word-match-card-$b');
      }
      check('짝 결과');

      // 게임 목록과 조건
      for (final (scene, count) in [('목록', 12), ('목록(단어가 모자라 잠김)', 3)]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => IconButton(
                key: const ValueKey('open'),
                icon: const Icon(Icons.sports_esports_outlined),
                onPressed: () => openWordGamePicker(context,
                    words: words(count),
                    reviews: {'w0': WordReview(step: 2, dueAt: DateTime(2020))},
                    language: '영어'),
              ),
            ),
          ),
        ));
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        check(scene);
        if (count >= 10) {
          await tapKey('word-game-settings');
          check('목록 조건');
          await tapKey('word-game-filter-due');
          check('목록 조건: 복습할 단어만');
        }
      }

      expect(measured, greaterThan(150), reason: '잰 글 조각이 너무 적다 - 화면이 안 떴다');
      expect(problems.toSet(), isEmpty, reason: problems.toSet().join('\n'));
      final fixed = [
        for (final key in _known.keys)
          if (key.$1 == name && !stillFailing.contains(key))
            "${key.$2}: 이제 기준을 넘는다 - _known에서 지운다",
      ];
      expect(fixed, isEmpty, reason: fixed.join('\n'));
    });
  }
}
