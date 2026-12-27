// 홈의 공유 문장 미리보기: 언어가 바뀔 때 다시 불러오기(정리 잡 반복 658).
//
// 기존 테스트는 한 번 불러오고 끝나서, 언어를 바꿀 때의 갈래를 `&&`↔`||`로
// 바꿔도 통과했다.
// - 언어를 바꿔 불러오다 실패하면 '불러오지 못했어요'를 보인다(조용한 새로고침만
//   보던 목록을 남긴다). `silent && items.isNotEmpty`를 `||`로 바꾸면 돌기만 한다
// - 불러오는 사이 언어가 바뀌면 늦게 온 옛 언어 답을 버린다
// - 같은 언어로 다시 그려지기만 하면 다시 부르지 않는다
//
// 실행: flutter test test/features/home/trending_sentences_reload_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/trending_sentences_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

SharedSentence _sentence(String id, String language, String text) =>
    SharedSentence(
      id: id,
      language: language,
      text: text,
      translation: '',
      pronunciation: '',
      topic: '',
      authorId: 'mina',
      authorName: 'Mina',
      likeCount: 1,
    );

/// 언어마다 답을 테스트가 정한다.
class _Repo implements SharedSentenceRepository {
  final answers = <String, Completer<List<SharedSentence>>>{};
  final calls = <String>[];

  Completer<List<SharedSentence>> answerFor(String language) =>
      answers.putIfAbsent(language, Completer.new);

  @override
  Future<List<SharedSentence>> popular({
    required String language,
    required String viewerId,
    int limit = 5,
  }) {
    calls.add(language);
    return answerFor(language).future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Repo repo;
  late ValueNotifier<String> language;
  late ValueNotifier<int> rebuilds;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = _Repo();
    language = ValueNotifier('영어');
    rebuilds = ValueNotifier(0);
  });

  Future<void> show(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnimatedBuilder(
              animation: Listenable.merge([language, rebuilds]),
              builder: (_, __) => TrendingSentencesPreview(
                language: language.value,
                onViewAll: () {},
                repository: repo,
              ),
            ),
          ),
        ),
      ));

  testWidgets('언어를 바꿔 불러오다 실패하면 돌기만 하지 않고 실패를 알린다', (tester) async {
    await show(tester);
    repo.answerFor('영어').complete([_sentence('e', '영어', 'Hello')]);
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);

    language.value = '일본어';
    await tester.pump();
    repo.answerFor('일본어').completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('공유된 문장을 불러오지 못했어요'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('불러오는 사이 언어가 바뀌면 늦게 온 옛 언어 답을 버린다', (tester) async {
    await show(tester);
    language.value = '일본어';
    await tester.pump();
    repo.answerFor('일본어').complete([_sentence('j', '일본어', 'こんにちは')]);
    await tester.pumpAndSettle();
    repo.answerFor('영어').complete([_sentence('e', '영어', 'Hello')]);
    await tester.pumpAndSettle();

    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('Hello'), findsNothing);
  });

  // 앱을 끄지 않고 몇 시간 뒤에 열어도 옛 목록이었다(안드로이드 점검 202번).
  testWidgets('한참 떠났다 돌아오면 조용히 다시 받는다', (tester) async {
    var now = DateTime(2026, 12, 23, 9);
    newDayClock = () => now;
    addTearDown(() => newDayClock = DateTime.now);
    await show(tester);
    repo.answerFor('영어').complete([_sentence('e', '영어', 'Hello')]);
    await tester.pumpAndSettle();
    final before = repo.calls.length;

    repo.answers['영어'] = Completer();
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    now = now.add(const Duration(hours: 2));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(RefreshAfterAway.settle);
    await tester.pump();
    expect(repo.calls.length, before + 1);
    expect(find.text('Hello'), findsOneWidget);

    repo.answerFor('영어').complete([_sentence('n', '영어', 'New one')]);
    await tester.pumpAndSettle();
    expect(find.text('New one'), findsOneWidget);
  });

  testWidgets('같은 언어로 다시 그려지기만 하면 다시 부르지 않는다', (tester) async {
    await show(tester);
    repo.answerFor('영어').complete(const []);
    await tester.pumpAndSettle();
    final before = repo.calls.length;

    rebuilds.value++;
    await tester.pumpAndSettle();
    expect(repo.calls.length, before);
  });

  // 손님 눈 목록 23 '파2'(12-25): 늦게 온 목록이 아래에서 읽던 것을 밀어냈다.
  testWidgets('불러오는 동안과 다 온 뒤의 높이가 같다', (tester) async {
    await show(tester);
    await tester.pump();
    final waiting = tester.getSize(find.byType(TrendingSentencesPreview));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repo.answerFor('영어').complete([_sentence('e', '영어', 'Hello')]);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(TrendingSentencesPreview)), waiting);
  });
}
