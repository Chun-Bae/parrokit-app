// 처음 온 사람의 첫 문장 고르기(사용자 요청 2026-12-25).
//
// 전에는 로그인하면 바로 빈 보관함이었다.
//
// 실행: flutter test test/features/home/starter_sentences_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/starter_sentences.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/starter_sentences_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버에 닿지 못하는 저장소.
class _Offline extends SentenceCloudStore {
  _Offline() : super(firestore: FakeFirebaseFirestore());

  @override
  Future<bool> isEmptyOnServer(String ownerId) async =>
      throw Exception('unavailable');
}

/// 담기가 한 번 실패하는 저장소.
class _FailsOnce extends SentenceCloudStore {
  _FailsOnce(FakeFirebaseFirestore firestore) : super(firestore: firestore);
  bool failed = false;

  @override
  Future<int> addMany(ownerId, items) async {
    if (!failed) {
      failed = true;
      throw Exception('permission-denied');
    }
    return super.addMany(ownerId, items);
  }
}

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
  });
  tearDown(() => MySentenceStore.cloud = null);

  test('배울 수 있는 언어마다 있고, 같은 수에 빈 칸과 겹치는 것이 없다', () {
    final counts = <int>{};
    for (final language in availableLearningLanguages) {
      final sentences = starterSentencesFor(language.label);
      counts.add(sentences.length);
      expect(sentences.length, greaterThan(starterPreselected));
      expect({for (final s in sentences) s.text}.length, sentences.length);
      for (final s in sentences) {
        expect(s.text.trim(), isNotEmpty);
        expect(s.translation.trim(), isNotEmpty);
        expect(s.pronunciation.trim(), isNotEmpty, reason: s.text);
        expect(sentenceCategories, contains(s.topic), reason: s.text);
      }
    }
    expect(counts.length, 1);
  });

  String? result;
  var returned = false;

  Future<void> pump(WidgetTester tester, {String accountId = 'me'}) async {
    result = null;
    returned = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await offerStarterSentences(context,
                  accountId: accountId, language: '영어');
              returned = true;
            },
            child: const Text('홈'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
  }

  Finder title() => find.byKey(const ValueKey('starter-title'));

  testWidgets('문장이 없는 계정에 한 번 뜨고, 셋이 미리 골라져 있어 바로 담을 수 있다', (tester) async {
    await pump(tester);
    expect(title(), findsOneWidget);
    await tester.tap(find.text('3개 담고 시작'));
    await tester.pumpAndSettle();

    final mine = await MySentenceStore.load('me');
    expect([for (final s in mine) s.text],
        [for (final s in starterSentencesFor('영어').take(3)) s.text]);
    expect(mine.every((s) => s.id.startsWith('my-')), isTrue);
    expect(mine.first.translation, '오늘 하루 어땠어요?');
    expect(result, '영어');

    // 다음에 켜면 다시 묻지 않는다.
    await pump(tester);
    expect(title(), findsNothing);
    expect(result, isNull);
  });

  testWidgets('고르고 빼면 수가 바뀌고, 하나도 없으면 담기가 꺼진다', (tester) async {
    await pump(tester);
    final all = starterSentencesFor('영어');
    await tester.tap(find.text(all[3].text));
    await tester.pump();
    expect(find.text('4개 담고 시작'), findsOneWidget);
    for (final s in all.take(4)) {
      await tester.tap(find.text(s.text));
      await tester.pump();
    }
    final button =
        tester.widget<FilledButton>(find.byKey(const ValueKey('starter-save')));
    expect(button.onPressed, isNull);
  });

  testWidgets('언어를 바꾸면 그 언어의 문장이 담기고 그 언어를 돌려준다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('starter-language-ja')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('starter-save')));
    await tester.pumpAndSettle();
    expect(result, '일본어');
    final mine = await MySentenceStore.load('me');
    expect(mine.length, 3);
    expect(mine.every((s) => s.language == '일본어'), isTrue);
  });

  testWidgets('건너뛰면 아무것도 담지 않고, 다시 묻지 않는다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('starter-skip')));
    await tester.pumpAndSettle();
    expect(await MySentenceStore.load('me'), isEmpty);
    expect(result, '영어', reason: '띄웠다는 뜻이라 이용 안내를 잇달아 띄우지 않는다');
    await pump(tester);
    expect(title(), findsNothing);
  });

  testWidgets('문장이 있던 사람에게는 뜨지 않는다', (tester) async {
    await MySentenceStore.add('me', language: '일본어', text: 'こんにちは');
    await pump(tester);
    expect(title(), findsNothing);
    expect(returned, isTrue);
    expect(result, isNull);
  });

  testWidgets('서버에 묻지 못하면 띄우지 않고, 다음에 이어지면 띄운다', (tester) async {
    MySentenceStore.cloud = _Offline();
    await pump(tester);
    expect(title(), findsNothing);
    expect(result, isNull);

    MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
    await pump(tester);
    expect(title(), findsOneWidget);
  });

  testWidgets('담지 못하면 창에 남아 까닭을 말하고, 다시 누르면 담긴다', (tester) async {
    MySentenceStore.cloud = _FailsOnce(firestore);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('starter-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('starter-failed')), findsOneWidget);
    expect(title(), findsOneWidget);
    // 화면 읽기가 저절로 읽는다.
    expect(tester.getSemantics(find.byKey(const ValueKey('starter-failed'))),
        containsSemantics(isLiveRegion: true, label: '담지 못했어요. 다시 눌러 주세요.'));

    await tester.tap(find.byKey(const ValueKey('starter-save')));
    await tester.pumpAndSettle();
    expect(title(), findsNothing);
    expect((await MySentenceStore.load('me')).length, 3);
  });

  testWidgets('가장 좁은 폰에 큰 글씨에서도 단추가 화면 안에 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byKey(const ValueKey('starter-skip'))).bottom,
        lessThanOrEqualTo(640));
    expect(tester.getRect(title()).top, greaterThanOrEqualTo(0));
    // 언어 칩은 한 줄에 다 들어온다.
    Rect chip(String code) =>
        tester.getRect(find.byKey(ValueKey('starter-language-$code')));
    expect(chip('zh').center.dy, moreOrLessEquals(chip('en').center.dy));
    expect(chip('zh').right, lessThanOrEqualTo(320 - 20 + 0.01));
  });

  // 위아래로 쌓으면 고를 문장이 하나도 안 보이고, 큰 글씨면 '건너뛰기'가 화면
  // 밖으로 넘쳤다(손님 눈 목록 20 '셔', 12-25).
  testWidgets('가로로 눕힌 폰에서도 문장이 셋은 보이고 단추가 화면 안에 있다', (tester) async {
    const screen = Size(914, 411);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    for (final scale in [1.0, 1.3]) {
      SharedPreferences.setMockInitialValues({});
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester);
      expect(tester.takeException(), isNull);
      final list = tester.getRect(find.byKey(const ValueKey('starter-list')));
      final third =
          tester.getRect(find.text(starterSentencesFor('영어')[2].text));
      expect(third.bottom, lessThanOrEqualTo(list.bottom), reason: '$scale');
      for (final key in ['starter-save', 'starter-skip']) {
        expect(tester.getRect(find.byKey(ValueKey(key))).bottom,
            lessThanOrEqualTo(screen.height),
            reason: '$key $scale');
      }
      await tester.tap(find.byKey(const ValueKey('starter-skip')));
      await tester.pumpAndSettle();
    }
  });
}
