// 하루 횟수를 다 쓴 사람(12-27, 손님 눈 목록 41 '너3').
//
// 단어 추가·단어 고치기·문장 고치기는 '내일 다시 쓸 수 있어요'로 끝났다. 패롯으로
// 더 받는 길은 더보기에만 있었고, 구독 길은 문장 추가에만 있었다.
//
// 실행: flutter test test/features/settings/more_assist_buttons_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 오늘 몫을 다 쓴 사람의 도우미. [give]를 부르면 패롯으로 받은 몫이 생긴다.
class UsedUpAssist implements SentenceAssist {
  UsedUpAssist({this.known = true});

  /// 처음부터 다 쓴 줄 아는지. 아니면 눌러 봐야 서버가 알려 준다.
  bool known;
  int _bought = 0;

  void give(int count) => _bought = count;

  @override
  int? get dailyLimit => 3;
  @override
  int? get remainingToday => known ? _bought : 1;
  @override
  int? get assistCredits => _bought;
  @override
  int? get exampleDailyLimit => 3;
  @override
  int? get examplesRemainingToday => known ? _bought : 1;
  @override
  int? get exampleCredits => _bought;
  @override
  int? get maxExamplesPerWord => 3;
  @override
  Future<void> refreshUsage() async {}

  Never _refuse({bool examples = false}) {
    known = true;
    throw SentenceAssistQuotaExceeded(examples: examples);
  }

  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      _refuse();
  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      _refuse();
  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async =>
      _refuse(examples: count > 0);
}

class _Subscription extends ChangeNotifier implements SubscriptionProvider {
  _Subscription(this.tier);
  @override
  final SubscriptionTier tier;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  _User(this.parrots);
  final int parrots;
  @override
  AppUser? get currentUser => AppUser(id: 'uid-1', parrots: parrots);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget usedUpApp(Widget home,
        {SubscriptionTier tier = SubscriptionTier.free,
        int parrots = 9,
        ThemeData? theme}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionProvider>(
            create: (_) => _Subscription(tier)),
        ChangeNotifierProvider<UserProvider>(create: (_) => _User(parrots)),
      ],
      child: MaterialApp(theme: theme ?? AppTheme.light, home: home),
    );

const _parrots = ValueKey('assist-more-parrots');

final _screens = <String, (Widget Function(SentenceAssist), ValueKey<String>)>{
  '문장 추가': (
    (assist) => AddSentenceScreen(language: '영어', assist: assist),
    const ValueKey('auto-fill-now'),
  ),
  '단어 추가': (
    (assist) => Scaffold(
        body: AddWordSheet(accountId: 'guest', language: '영어', assist: assist)),
    const ValueKey('fill-word-meaning'),
  ),
  '단어 고치기': (
    (assist) => Scaffold(
          body: WordEditSheet(
            word: MyWord(id: 'w', language: '영어', word: 'huge', meaning: ''),
            accountId: 'guest',
            assist: assist,
          ),
        ),
    const ValueKey('edit-word-fill'),
  ),
};

Future<void> _type(WidgetTester tester, String screen) async {
  final field = switch (screen) {
    '문장 추가' => 'sentence-text',
    '단어 추가' => 'word-input',
    _ => null,
  };
  if (field == null) return;
  await tester.enterText(find.byKey(ValueKey(field)), 'huge');
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  bool canPress(WidgetTester tester, Key key) =>
      tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed != null;

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final MapEntry(key: name, value: (build, fill)) in _screens.entries) {
    testWidgets('$name: 다 쓴 자리에서 더 받고 돌아오면 단추가 다시 켜진다', (tester) async {
      await phone(tester);
      final assist = UsedUpAssist();
      await tester.pumpWidget(usedUpApp(build(assist)));
      await tester.pumpAndSettle();
      await _type(tester, name);

      expect(find.text(assistQuotaExhaustedMessage), findsOneWidget);
      expect(canPress(tester, fill), isFalse);
      expect(find.text('구독 보기'), findsWidgets);

      await tester.ensureVisible(find.byKey(_parrots).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_parrots).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('assist-usage-buy-assist')),
          findsOneWidget);
      // 드는 패롯은 단추 안에 있다(12-29).
      expect(find.byType(CurrencyAmount), findsNWidgets(2));
      expect(find.text('패롯 충전하기'), findsNothing, reason: '패롯이 넉넉하다');

      assist.give(5);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(assistQuotaExhaustedMessage), findsNothing);
      expect(find.byKey(_parrots), findsNothing);
      expect(canPress(tester, fill), isTrue);
    });

    testWidgets('$name: 눌러서야 다 쓴 줄 알아도 까닭은 한 번만 적는다', (tester) async {
      await phone(tester);
      await tester.pumpWidget(usedUpApp(build(UsedUpAssist(known: false))));
      await tester.pumpAndSettle();
      await _type(tester, name);
      expect(find.byKey(_parrots), findsNothing);

      await tester.ensureVisible(find.byKey(fill));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(fill));
      await tester.pumpAndSettle();
      expect(find.text(assistQuotaExhaustedMessage), findsOneWidget);
      expect(find.byKey(_parrots), findsWidgets);
    });
  }

  testWidgets('문장 고치기에서도 더 받는 길이 있다', (tester) async {
    await phone(tester);
    const sentence = DefaultConversationSentence(
        id: 'my-1',
        language: '영어',
        text: 'How are you?',
        translation: '',
        pronunciation: '',
        topic: '');
    await tester.pumpWidget(usedUpApp(Scaffold(
      body: SentenceEditDialog(sentence: sentence, assist: UsedUpAssist()),
    )));
    await tester.pumpAndSettle();
    expect(find.text(assistQuotaExhaustedMessage), findsOneWidget);
    expect(find.byKey(_parrots), findsOneWidget);
  });

  testWidgets('구독 중이면 구독 길은 안 보이고 패롯 길만 보인다', (tester) async {
    await phone(tester);
    await tester.pumpWidget(usedUpApp(
        AddSentenceScreen(language: '영어', assist: UsedUpAssist()),
        tier: SubscriptionTier.pro));
    await tester.pumpAndSettle();
    expect(find.byKey(_parrots), findsOneWidget);
    expect(find.text('구독 보기'), findsNothing);
  });

  // 전에는 '패롯 받기'를 눌러 창을 하나 더 띄워야 길이 보였다(12-29).
  testWidgets('패롯이 모자라면 받는 길이 같은 창에 있다', (tester) async {
    await phone(tester);
    await tester.pumpWidget(usedUpApp(
        AddSentenceScreen(language: '영어', assist: UsedUpAssist()),
        parrots: 1));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_parrots));
    await tester.pumpAndSettle();
    expect(find.textContaining('패롯이 2개 모자라요'), findsOneWidget);
    expect(find.text('패롯이 모자라요'), findsNothing);
    expect(find.textContaining('광고'), findsOneWidget);
    expect(find.text('패롯 충전하기'), findsOneWidget);
  });

  testWidgets('창 안에서 못 샀으면 까닭이 그 창 안에 보인다', (tester) async {
    await phone(tester);
    await tester.pumpWidget(
        usedUpApp(AddSentenceScreen(language: '영어', assist: UsedUpAssist())));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_parrots));
    await tester.pumpAndSettle();
    // 테스트에는 서버가 없어 늘 못 산다.
    await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
    await tester.pumpAndSettle();
    final note = find.byKey(const ValueKey('assist-usage-buy-note'));
    expect(note, findsOneWidget);
    expect(tester.getRect(note).bottom, lessThan(915));
    expect(find.byType(SnackBar), findsNothing);
  });
}
