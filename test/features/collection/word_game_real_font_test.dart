// 단어 게임의 줄 나누기와 카드 높이를 **앱 글꼴**로 잰다(2026-12-12).
//
// 다른 테스트는 테스트 기본 글꼴로 돈다. 그 글꼴은 글자마다 폭이 글자 크기와
// 같은 네모라, 폭과 줄 높이가 늘 정수로 떨어진다. 실제 글꼴은 글자마다 폭이
// 다르고 소수점이 붙는다('가나다 abc'가 65.926). 딱 맞게 재는 자리(줄을 나눈
// 글이 그리다 다시 나뉘지 않는지, 잰 높이에 줄이 다 들어가는지)는 그런 폭에서
// 어긋나기 쉬운데, 정수 폭으로는 그것이 드러나지 않는다.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';

const _korean = [
  '잘',
  '부러지는,',
  '깨지기',
  '쉬운',
  '긴장한',
  '경향',
  '미묘한',
  '차이',
  '어떤',
  '것을',
  '자기에게',
  '이롭게',
  '써먹다',
  '우리',
  '같이',
  '도서관에',
  '가서',
  '공부하자',
  '~을',
  '기대하다',
  '(값이)',
  '비싼',
  '포기하다,',
  '그만두다',
  '일정',
  '제안',
  '거대한',
  '하다',
];
const _english = [
  'take',
  'advantage',
  'of',
  'look',
  'forward',
  'to',
  'nervous',
  'suggestion',
  'schedule',
  'brittle',
  "don't",
  'give',
  'up',
  'internationalization',
  'well-known',
  'a',
  'I',
  'responsibility',
  'trend',
  'What',
];

int _linesOf(String text, TextStyle style, double width, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: width);
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

double _widthOf(String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('IBMPlexSansKR');
    for (final file in Directory('assets/fonts/IBMPlexSansKR')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf'))) {
      loader.addFont(
          file.readAsBytes().then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  /// 게임 화면이 쓰는 글꼴 셋: 굵은 단어, 뜻, 본문.
  Future<(TextStyle, TextStyle, TextStyle)> stylesOf(
      WidgetTester tester) async {
    late (TextStyle, TextStyle, TextStyle) styles;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(builder: (context) {
        styles = (
          context.texts.titleMedium
              .copyWith(fontWeight: FontWeight.w800, height: 1.25),
          context.texts.bodyMedium.copyWith(height: 1.25),
          context.texts.bodyLarge,
        );
        return const SizedBox();
      }),
    ));
    return styles;
  }

  testWidgets('앱 글꼴이 실렸다: 글자 폭이 글자 크기의 배수가 아니다', (tester) async {
    final (_, meaning, _) = await stylesOf(tester);
    expect(meaning.fontFamily, 'IBMPlexSansKR');
    final width = _widthOf('가나다 abc', meaning, TextScaler.noScaling);
    expect(width, isNot(closeTo(7 * meaning.fontSize!, 0.01)),
        reason: '테스트 기본 글꼴이면 일곱 글자가 글자 크기의 일곱 배다');
    expect(width % 1, isNot(0), reason: '소수점이 붙는 폭이어야 한다: $width');
  });

  testWidgets('아무 글이나 넣어도: 나눈 줄 그대로 그려지고, 잰 높이에 다 들어간다', (tester) async {
    final (word, meaning, body) = await stylesOf(tester);
    final rng = Random(1);
    for (var round = 0; round < 2000; round++) {
      final pool = rng.nextInt(3) == 0
          ? _english
          : (rng.nextBool() ? _korean : [..._korean, ..._english]);
      final text = [
        for (var i = 0; i < 1 + rng.nextInt(6); i++)
          pool[rng.nextInt(pool.length)],
      ].join(' ');
      final scaler = TextScaler.linear(
          const [1.0, 1.0, 0.85, 1.15, 1.3, 1.6][rng.nextInt(6)]);
      final at = '"$text" 글자 ${scaler.scale(1)}배 (${round + 1}번째)';

      // 1. 띄어쓰기에서 나눈 글(문제·보기·결과 줄)은 그리다 다시 나뉘지 않는다.
      //    카드보다 넓은 낱말이 낀 글은 그 줄이 더 나뉘는 것이 맞아 뺀다.
      final style = [word, meaning, body][rng.nextInt(3)];
      final width = 60 + rng.nextDouble() * 260;
      final wrapped =
          wordGameWrappedAtSpaces(text, style, width, textScaler: scaler);
      final widest = text
          .split(' ')
          .map((part) => _widthOf(part, style, scaler))
          .reduce(max);
      if (widest <= width) {
        expect(_linesOf(wrapped, style, width, scaler),
            '\n'.allMatches(wrapped).length + 1,
            reason: '$at 폭 $width: ${wrapped.replaceAll('\n', '/')}');
      }

      // 짝 카드: 단어든 뜻이든, 폭 60~130.
      final cardStyle = rng.nextBool() ? word : meaning;
      final cardWidth = 60 + rng.nextDouble() * 70;
      final where = '$at 카드 폭 $cardWidth';

      // 2. 줄인 알파벳 낱말은 한 줄에 들어간다(줄이는 한도에 걸린 것은 뺀다).
      final scale = wordMatchCardFontScale(text, cardStyle, cardWidth,
          textScaler: scaler);
      final fitted = scale == 1
          ? cardStyle
          : cardStyle.copyWith(fontSize: cardStyle.fontSize! * scale);
      if (scale < 1 && scale > wordMatchCardMinFontScale) {
        for (final part in text.split(' ')) {
          if (!RegExp('[A-Za-z]').hasMatch(part)) continue;
          expect(_linesOf(part, fitted, cardWidth, scaler), 1,
              reason: '$where: $part (배율 $scale)');
        }
      }

      // 3. 카드 글도 나눈 줄 그대로 그려진다.
      final shown =
          wordMatchCardWrapped(text, fitted, cardWidth, textScaler: scaler);
      if (shown != text) {
        expect(_linesOf(shown, fitted, cardWidth, scaler),
            '\n'.allMatches(shown).length + 1,
            reason: '$where: ${shown.replaceAll('\n', '/')}');
      }

      // 4. 띄어쓰기 없는 긴 낱말: 줄 길이를 골라도 줄 수는 그대로다.
      final joined = text.replaceAll(' ', '');
      final even =
          wordMatchCardEvenLines(joined, fitted, cardWidth, textScaler: scaler);
      expect(_linesOf(even, fitted, cardWidth, scaler),
          _linesOf(joined, fitted, cardWidth, scaler),
          reason: '$where: ${even.replaceAll('\n', '/')}');

      // 5. 잰 높이만큼의 카드에는 그 글의 줄이 다 들어간다(네 줄까지).
      final height = wordMatchCardTextHeight(text, cardStyle, cardWidth,
          textScaler: scaler);
      final inCard = wordMatchCardWrapped(text, fitted, cardWidth,
          maxHeight: height, textScaler: scaler);
      expect(
          wordMatchCardLinesThatFit(inCard, fitted, cardWidth, height,
              textScaler: scaler),
          min(_linesOf(inCard, fitted, cardWidth, scaler),
              wordMatchCardMaxLines),
          reason: '$where: 높이 $height');
    }
  });

  group('짝 맞추기 판', () {
    const cards = [
      WordMatchCard(wordId: 'a', text: 'take advantage of', isWord: true),
      WordMatchCard(wordId: 'a', text: '어떤 것을 자기에게 이롭게 잘 써먹다', isWord: false),
      WordMatchCard(wordId: 'b', text: 'brittle', isWord: true),
      WordMatchCard(wordId: 'b', text: '잘 부러지는, 깨지기 쉬운', isWord: false),
      WordMatchCard(wordId: 'c', text: 'look forward to', isWord: true),
      WordMatchCard(wordId: 'c', text: '우리 같이 도서관에 가서 공부하자', isWord: false),
      WordMatchCard(wordId: 'd', text: 'responsibility', isWord: true),
      WordMatchCard(wordId: 'd', text: '긴장한', isWord: false),
      WordMatchCard(wordId: 'e', text: 'internationalization', isWord: true),
      WordMatchCard(
          wordId: 'e', text: '이용하다, 활용하다, 기회로 삼다, 틈을 타다', isWord: false),
      WordMatchCard(wordId: 'f', text: 'trend', isWord: true),
      WordMatchCard(wordId: 'f', text: '경향', isWord: false),
    ];

    testWidgets('폰 폭마다, 글자 크기마다: 반쯤 잘린 줄이 없고 나눈 줄 그대로다', (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final width in const [
        320.0,
        360.0,
        375.0,
        393.0,
        402.0,
        412.0,
        440.0
      ]) {
        for (final scale in const [0.85, 1.0, 1.15, 1.3]) {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
            ),
          ));
          await tester.pumpAndSettle();
          final at = '폭 $width 글자 $scale배';
          expect(tester.takeException(), isNull, reason: at);

          var seen = 0;
          for (var card = 0; card < cards.length; card++) {
            final tile = find.byKey(ValueKey('word-match-card-$card'));
            if (tile.evaluate().isEmpty) continue; // 아래로 밀려 아직 안 만든 카드
            seen++;
            final text = tester.widget<Text>(
                find.descendant(of: tile, matching: find.byType(Text)));
            final paragraph = tester.renderObject<RenderParagraph>(
                find.descendant(of: tile, matching: find.byType(RichText)));
            final painter = TextPainter(
              text: paragraph.text,
              textDirection: TextDirection.ltr,
              textScaler: paragraph.textScaler,
            )..layout(maxWidth: paragraph.constraints.maxWidth);
            final lines = painter.computeLineMetrics();
            final lineHeight = painter.height / lines.length;
            painter.dispose();
            final where = '$at 카드 $card "${cards[card].text}"';

            // 적는 줄이 카드 안에 온전히 들어간다.
            final shownLines = min(lines.length, text.maxLines!);
            expect(shownLines * lineHeight,
                lessThanOrEqualTo(paragraph.constraints.maxHeight + 0.5),
                reason: where);
            // 줄 수를 줄여서 맞춘 것이 아니다: 네 줄까지는 다 적는다.
            expect(text.maxLines, greaterThanOrEqualTo(min(lines.length, 4)),
                reason: where);
            // 나눈 글은 나눈 줄 그대로 그려진다.
            if (text.data!.contains('\n')) {
              expect(lines.length, '\n'.allMatches(text.data!).length + 1,
                  reason: '$where: ${text.data!.replaceAll('\n', '/')}');
            }
          }
          expect(seen, greaterThanOrEqualTo(6), reason: at);
        }
      }
    });
  });
}
