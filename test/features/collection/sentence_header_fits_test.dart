// 작은 폰과 큰 글씨에서 문장 상세 머리줄이 화면 안에 다 들어오는지(손님 눈 목록 25
// '퍼2', 12-25).
//
// 언어·주제, 단계, 단추 셋을 한 줄에 세워, 단계 이름이 길어지면('Lv.7 내 말 같은')
// 공유 단추가 화면 밖으로 밀렸다. 오래 쓴 사람일수록 걸린다.
//
// 실행: flutter test test/features/collection/sentence_header_fits_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  for (final (width, scale) in [(360.0, 1.0), (360.0, 1.3), (320.0, 1.3)]) {
    for (final points in [0, 150]) {
      testWidgets('폭 $width, 글씨 $scale배, 점수 $points에서 단추가 다 보인다',
          (tester) async {
        SharedPreferences.setMockInitialValues({
          '${SentenceActivityStore.keyPrefix}guest': jsonEncode({
            's1': SentenceActivity(listenCount: points, listenPoints: points)
                .toJson(),
          }),
        });
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late BuildContext page;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: Builder(builder: (context) {
            page = context;
            return const SizedBox.expand();
          })),
        ));
        unawaited(showSentenceDetails(
          page,
          accountId: 'guest',
          sentence: const DefaultConversationSentence(
            id: 's1',
            language: '중국어',
            text: '你好',
            translation: '안녕',
            pronunciation: 'nǐ hǎo',
            topic: '여행',
          ),
        ));
        await tester.pumpAndSettle();

        final level = points == 0 ? 1 : SentenceAffinity.maxLevel;
        expect(find.textContaining('Lv.$level'), findsWidgets);
        for (final name in ['좋아요', '문장 공유']) {
          final button = tester.getRect(find.byTooltip(name));
          expect(button.right, lessThanOrEqualTo(width), reason: name);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
