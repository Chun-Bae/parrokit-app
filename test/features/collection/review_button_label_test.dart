// 복습 등급 단추 글자(안드로이드 점검 69번, 12-21).
//
// 글꼴 1.3 + 디스플레이 크기 가장 크게(약 316dp)에서 '알아/요', '쉬워/요'로
// 글자 가운데서 줄이 갈렸다. 단어 복습·문장 복습 단추는 ReviewButtonLabel로
// 한 줄로 두고 넘칠 때만 줄인다.
//
// 실행: flutter test test/features/collection/review_button_label_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';

void main() {
  testWidgets('아주 좁은 화면·큰 글꼴에서도 세 단추 글자가 한 줄이다', (tester) async {
    tester.view.physicalSize = const Size(316, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (final label in ['다시', '알아요', '쉬워요']) ...[
              if (label != '다시') const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () {},
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: ReviewButtonLabel(label),
                ),
              ),
            ],
          ]),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    for (final label in ['다시', '알아요', '쉬워요']) {
      final size = tester.getSize(find.text(label));
      // 두 줄로 갈리면 높이가 폭보다 커진다.
      expect(size.height, lessThan(size.width), reason: '$label: $size');
    }
  });
}
