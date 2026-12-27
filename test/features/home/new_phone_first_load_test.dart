// 새 폰에서 같은 계정으로 들어온 사람(손님 눈 목록 38 '테2', 12-26).
//
// 느린 인터넷에서 새 폰을 켜 보니(에뮬레이터) 문장 358개, Lv.3인 사람이
// 'Lv.1', '0 / 5번', '아직 연습한 문장이 없어요'를 봤다. 서버에 못 닿으면
// Firestore가 오류 대신 빈 목록을 주는데 그것을 '없다'로 읽었다. 인터넷이 돌아온
// 뒤에도 그대로였다.
//
// 실행: flutter test test/features/home/new_phone_first_load_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_badge.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/sentence_history_dashboard.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/today_start_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Meta implements SnapshotMetadata {
  const _Meta(this.isFromCache);
  @override
  final bool isFromCache;
  @override
  bool get hasPendingWrites => false;
}

// ignore: subtype_of_sealed_class
class _Snap implements QuerySnapshot<Map<String, dynamic>> {
  _Snap(this.docs, {required bool cached}) : metadata = _Meta(cached);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  @override
  final SnapshotMetadata metadata;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// 끊긴 동안 받아 둔 것(빈 것)만 주고, 이어지면 서버 답을 준다.
// ignore: subtype_of_sealed_class, must_be_immutable
class _Query implements Query<Map<String, dynamic>> {
  final answers = StreamController<_Snap>.broadcast();
  int listens = 0;

  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) async* {
    listens++;
    yield _Snap(const [], cached: true);
    yield* answers.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 인터넷이 이어지기 전에는 빈 목록을 준다.
class _NewPhone extends SentenceCloudStore {
  _NewPhone() : super(firestore: FakeFirebaseFirestore());
  final online = Completer<void>();

  static final all = [
    DefaultConversationSentence(
      id: 'my-1',
      language: '영어',
      text: 'I am still here.',
      translation: '',
      pronunciation: '',
      topic: '일상',
      addedAt: DateTime(2026, 12, 1),
    ),
  ];

  @override
  Future<List<DefaultConversationSentence>> loadCached(String ownerId) async =>
      online.isCompleted ? all : const [];

  @override
  Future<List<DefaultConversationSentence>> load(String ownerId) =>
      loadCached(ownerId);

  @override
  Future<List<DefaultConversationSentence>> loadSure(String ownerId) async {
    await online.future;
    return all;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => MySentenceStore.cloud = null);

  group('목록이 비었을 때 서버에 묻기', () {
    test('이어질 때까지 기다리고, 여럿이 물어도 한 번만 지켜본다', () async {
      final query = _Query();
      final done = <bool>[];
      unawaited(serverHasNone(query, name: 'sentences.a').then(done.add));
      unawaited(serverHasNone(query, name: 'sentences.a').then(done.add));
      await pumpEventQueue();
      expect(done, isEmpty, reason: '받아 둔 빈 것을 답으로 치면 안 된다');
      expect(query.listens, 1);

      query.answers.add(_Snap(const [], cached: false));
      await pumpEventQueue();
      expect(done, [true, true]);
    });

    test('한 번 없다고 들은 폰은 인터넷 없이도 바로 안다', () async {
      final query = _Query();
      final first = serverHasNone(query, name: 'words.b');
      await pumpEventQueue();
      query.answers.add(_Snap(const [], cached: false));
      expect(await first, isTrue);
      expect(await serverHasNone(_Query(), name: 'words.b'), isTrue);
      // 다른 계정은 따로 묻는다.
      expect(
          serverHasNone(_Query(), name: 'words.c')
              .timeout(const Duration(milliseconds: 50)),
          throwsA(isA<TimeoutException>()));
    });
  });

  testWidgets('문장 카드는 서버가 답할 때까지 "없어요"라고 하지 않는다', (tester) async {
    final cloud = _NewPhone();
    MySentenceStore.cloud = cloud;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
          body: SingleChildScrollView(
              child: SentenceHistoryDashboard(
                  accountId: 'u1', language: '영어', compact: true))),
    ));
    await tester.pump(const Duration(seconds: 30));
    expect(find.textContaining('없어요'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    cloud.online.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('오늘 복습 1개'), findsOneWidget);
  });

  testWidgets('레벨과 오늘 한 수는 모르면 –로 적는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Column(children: [
          const LevelBadge(level: null, color: Colors.blue),
          TodayStartBar(completed: null, goal: 5, onStart: () {}),
        ]),
      ),
    ));
    expect(find.text('Lv.–'), findsOneWidget);
    expect(find.textContaining('– / 5번', findRichText: true), findsOneWidget);
    expect(find.text('오늘 목표 완료'), findsNothing);
  });

  test('서버 기록을 받기 전에는 waiting이 켜져 있고, 못 받았다가 이어지면 저절로 받는다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final firestore = FakeFirebaseFirestore();
    await firestore
        .doc('users/u1/progress/parrot.xp.v2')
        .set({ProgressCloudSync.valueField: encodeProgressValue(5000)});
    var fails = 1;
    final sync = ProgressCloudSync(
      firestore: firestore,
      prefs: () async {
        if (fails-- > 0) throw StateError('못 받음');
        return SharedPreferences.getInstance();
      },
    );
    final attached = sync.attach('u1');
    expect(sync.waiting.value, 'u1');
    await attached;
    // 앱을 나갔다 오거나 연습하지 않아도 받는다.
    for (var i = 0; i < 20 && sync.waiting.value != null; i++) {
      await pumpEventQueue();
    }
    expect(sync.waiting.value, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('parrokit.parrot.xp.v2.u1'), 5000);
    await sync.attach(null);
    expect(sync.waiting.value, isNull);
  });

  group('학습 언어', () {
    tearDown(() => AppConfig.loadFromPrefs());

    test('고르지 않은 폰은 담아 둔 것이 가장 많은 언어로 연다', () {
      expect(mostSavedLanguage(['일본어', '일본어', '영어'], now: '영어'), '일본어');
      expect(mostSavedLanguage(['중국어'], now: '영어'), '중국어');
      expect(mostSavedLanguage(['일본어', '영어'], now: '영어'), '영어');
      expect(mostSavedLanguage(const [], now: '영어'), isNull);
    });

    test('고르지 않은 폰은 다른 설정을 저장해도 고른 것으로 안 친다', () async {
      await AppConfig.loadFromPrefs();
      expect(AppConfig.homeLanguageChosen, isFalse);
      AppConfig.autoNext = false;
      await AppConfig.saveToPrefs();
      await AppConfig.loadFromPrefs();
      expect(AppConfig.homeLanguageChosen, isFalse);

      AppConfig.homeLanguage = '일본어';
      await AppConfig.saveToPrefs();
      await AppConfig.loadFromPrefs();
      expect(AppConfig.homeLanguageChosen, isTrue);
      expect(AppConfig.homeLanguage, '일본어');
    });
  });
}
