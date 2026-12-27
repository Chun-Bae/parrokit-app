// 문장·단어 하나를 친구에게 보내거나 복사하는 사람(손님 눈 목록 43 '퍼3', 12-27).
//
// 글을 길게 눌러도 고를 수 없었고, 단어에는 공유가 없었고, 내 문장을 보내면
// 커뮤니티 닉네임이 함께 갔다.
//
// 실행: flutter test test/features/collection/copy_and_share_detail_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  final sent = <String>[];
  String? copied;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
    sent.clear();
    copied = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'), (_) async => 1);
    messenger.setMockMethodCallHandler(share, (call) async {
      sent.add((call.arguments as Map)['text'] as String);
      return 'dev.fluttercommunity.plus/share/dismissed';
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
  });
  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(share, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<BuildContext> page(WidgetTester tester,
      {Size size = const Size(400, 900), double scale = 1}) async {
    tester.view.physicalSize = size;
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
    return page;
  }

  Future<void> openSentence(WidgetTester tester, {String authorId = ''}) async {
    unawaited(showSentenceDetails(
      await page(tester),
      accountId: 'me',
      sentence: DefaultConversationSentence(
        id: 's1',
        language: '영어',
        text: 'See you at noon',
        translation: '정오에 봐요',
        pronunciation: '',
        topic: '일상',
        author: '닉네임',
        authorId: authorId,
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openWord(WidgetTester tester,
      {Size size = const Size(400, 900), double scale = 1}) async {
    unawaited(showWordDetails(
      await page(tester, size: size, scale: scale),
      accountId: 'me',
      word: MyWord(
          id: 'w1',
          language: '영어',
          word: 'noon',
          meaning: '정오',
          examples: const [
            WordExample(text: 'See you at noon', translation: '정오에 봐요'),
          ]),
    ));
    await tester.pumpAndSettle();
  }

  /// [text]를 길게 눌러 뜬 차림표에서 [items]를 차례로 누른다.
  Future<void> hold(
      WidgetTester tester, String text, List<String> items) async {
    // 첫 낱말 위를 누른다. 글 오른쪽의 빈 자리에는 고를 것이 없다.
    await tester.longPressAt(
        tester.getTopLeft(find.text(text).first) + const Offset(10, 8));
    await tester.pumpAndSettle();
    for (final item in items) {
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('문장을 길게 누르면 그 말만 복사한다', (tester) async {
    await openSentence(tester);
    await hold(tester, 'See you at noon', ['Copy']);
    expect(copied, 'See');
  });

  testWidgets('모두 고르면 누른 글 하나만 복사한다', (tester) async {
    await openSentence(tester);
    await hold(tester, 'See you at noon', ['Select all', 'Copy']);
    expect(copied, 'See you at noon');
    await hold(tester, '정오에 봐요', ['Select all', 'Copy']);
    expect(copied, '정오에 봐요');
  });

  testWidgets('내 문장을 보내면 닉네임이 빠지고, 남의 문장이면 남는다', (tester) async {
    await openSentence(tester, authorId: 'me');
    await tester.tap(find.byTooltip('문장 공유'));
    await tester.pumpAndSettle();
    expect(sent.single, 'See you at noon\n정오에 봐요\n\nParrokit에서 함께 연습해요.');
    await tester.pumpWidget(const SizedBox.shrink());

    await openSentence(tester, authorId: 'other');
    await tester.tap(find.byTooltip('문장 공유'));
    await tester.pumpAndSettle();
    expect(sent.last, contains('by 닉네임'));
  });

  testWidgets('단어도 뜻과 예문까지 보낸다', (tester) async {
    await openWord(tester);
    await tester.tap(find.byTooltip('단어 공유'));
    await tester.pumpAndSettle();
    expect(sent.single,
        'noon\n정오\n\nSee you at noon\n정오에 봐요\n\nParrokit에서 함께 연습해요.');
  });

  testWidgets('단어 예문은 길게 누르면 복사하고, 그냥 누르면 고치기가 열린다', (tester) async {
    await openWord(tester);
    await hold(tester, 'See you at noon', ['Copy']);
    expect(copied, 'See');
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byKey(const ValueKey('edit-word-example-0')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('작은 폰과 큰 글씨에서도 단어 단추가 화면 안에 있다', (tester) async {
    await openWord(tester, size: const Size(320, 640), scale: 1.3);
    expect(
        tester.getRect(find.byTooltip('단어 공유')).right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });
}
