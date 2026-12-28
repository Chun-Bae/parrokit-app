// 지난주 어느 날 무엇을 연습했는지 찾아보는 사람(손님 눈 목록 50 '기3', 12-27).
//
// 학습 캘린더에서 날짜를 누르면 횟수만 나와, 그날의 문장을 다시 찾을 길이
// 없었다. 틀리면
// - 다른 날 문장이 섞인다
// - 마이크만 켜고 만 문장이 연습한 것처럼 나온다
// - 옛 기록을 합친 줄의 최고 점수를 그날 점수처럼 보여 준다
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_garden_preview.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PracticeAttempt _attempt(
  String id,
  DateTime at, {
  double? score = 0.9,
  String heard = 'said',
  bool success = true,
  bool manual = false,
  PracticeFold? folded,
}) =>
    PracticeAttempt(
      at: at,
      sentenceId: id,
      score: score,
      heard: heard,
      success: success,
      manual: manual,
      durationMs: 1000,
      folded: folded,
    );

void main() {
  final day = DateTime(2026, 11, 20);

  group('그날 따라 말한 문장', () {
    test('그날 것만, 먼저 한 것부터, 그날 가장 잘한 점수로', () {
      final log = [
        _attempt('b', DateTime(2026, 11, 20, 23, 59), score: 0.7),
        _attempt('a', DateTime(2026, 11, 20, 0, 0), score: 0.6, success: false),
        _attempt('a', DateTime(2026, 11, 20, 9), score: 0.94),
        _attempt('a', DateTime(2026, 11, 20, 10), score: 0.8),
        _attempt('a', DateTime(2026, 11, 21, 0, 0), score: 1),
        _attempt('c', DateTime(2026, 11, 19, 23, 59)),
      ];
      final found = practicedOn(log, day);
      expect(found.keys, ['a', 'b']);
      expect(found['a'], 0.94);
      expect(found['b'], 0.7);
    });

    test('마이크만 켠 것은 빼고, 직접 완료한 것과 합친 줄은 점수 없이 넣는다', () {
      final at = DateTime(2026, 11, 20, 9);
      final found = practicedOn([
        _attempt('silent', at, score: 0, heard: '', success: false),
        _attempt('hand', at, score: null, heard: '', manual: true),
        _attempt('old', at,
            score: 0.99,
            folded: const PracticeFold(
                attempts: 30, successes: 20, manualCount: 0)),
      ], day);
      expect(found, {'hand': null, 'old': null});
    });
  });

  Future<void> open(WidgetTester tester, {int sentences = 2}) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      for (var i = 0; i < sentences; i++) {
        await MySentenceStore.add(guestAccountId,
            language: i == 0 ? '영어' : '일본어',
            text: 'Sentence $i',
            translation: '뜻 $i');
      }
      final ids = {
        for (final s in await MySentenceStore.load(guestAccountId)) s.text: s.id
      };
      for (var i = 0; i < sentences; i++) {
        await PracticeLogStore.add(
            guestAccountId,
            _attempt(ids['Sentence $i']!, DateTime(2026, 11, 20, 9, i),
                score: 0.94));
      }
      await PracticeLogStore.add(
          guestAccountId, _attempt('gone', DateTime(2026, 11, 20, 12)));
      await PracticeLogStore.add(guestAccountId,
          _attempt(ids['Sentence 0']!, DateTime(2026, 11, 19, 9)));
    });
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>(
      create: (_) => _User(),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyGardenPreview(
              accountId: guestAccountId,
              practiceCounts: const {'2026-11-20': 3, '2026-11-19': 1},
              practiceGoals: const {},
              dailyGoal: 5,
              now: DateTime(2026, 11, 21),
            ),
          ),
        ),
      ),
    ));
  }

  Future<void> tapDay(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip(label));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  testWidgets('날짜를 누르면 그날 문장이 나오고, 누르면 문장 상세가 열린다', (tester) async {
    await open(tester);
    expect(find.text('Sentence 0'), findsNothing);
    await tapDay(tester, '11월 20일, 따라 말하기 3번');
    expect(find.text('Sentence 0'), findsOneWidget);
    expect(find.text('Sentence 1'), findsOneWidget);
    expect(find.text('94점'), findsNWidgets(2));
    expect(find.text('지운 문장 1개'), findsOneWidget);

    await tapDay(tester, '11월 19일, 따라 말하기 1번');
    expect(find.text('Sentence 0'), findsOneWidget);
    expect(find.text('Sentence 1'), findsNothing);
    expect(find.text('90점'), findsOneWidget);
    expect(find.byKey(const ValueKey('day-practice-gone')), findsNothing);

    await tester.tap(find.text('Sentence 0'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('speak-sentence')), findsOneWidget);
  });

  testWidgets('문장이 하나뿐인 날에도 그 줄만 단추로 읽힌다', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await tapDay(tester, '11월 19일, 따라 말하기 1번');

    // 줄이 하나면 캘린더 카드의 글과 합쳐져 카드 전체가 단추 하나가 됐다.
    final row = tester.getSemantics(find.text('Sentence 0'));
    expect(row, containsSemantics(isButton: true, hasTapAction: true));
    expect(row.label, startsWith('Sentence 0'));
    expect(row.label, isNot(contains('11월 19일')));
    handle.dispose();
  });

  testWidgets('같은 날을 다시 누르면 닫힌다', (tester) async {
    await open(tester);
    // 고르기 전에는 날짜 줄이 없다. '날짜를 누르면 … 볼 수 있어요'라는 안내도
    // 적지 않는다(군더더기 덜기, 12-27).
    const line = ValueKey('calendar-day-line');
    expect(find.byKey(line), findsNothing);
    expect(find.textContaining('날짜를 누르면'), findsNothing);
    await tapDay(tester, '11월 20일, 따라 말하기 3번');
    expect(find.byKey(line), findsOneWidget);
    await tapDay(tester, '11월 20일, 따라 말하기 3번');
    expect(find.text('Sentence 0'), findsNothing);
    expect(find.byKey(line), findsNothing);
  });

  testWidgets('많이 연습한 날은 다섯 줄만 보이고 펼칠 수 있다', (tester) async {
    await open(tester, sentences: 8);
    await tapDay(tester, '11월 20일, 따라 말하기 3번');
    expect(find.textContaining('Sentence '), findsNWidgets(5));
    await tester.tap(find.text('3개 더 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sentence '), findsNWidgets(8));
    expect(find.byKey(const ValueKey('day-practice-more')), findsNothing);
  });
}
