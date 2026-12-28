// 인터넷이 느린 사람(손님 눈 목록 4 '버', 2026-12-24).
//
// 에뮬레이터를 3G 속도로 묶고 보니:
// - 단어 탭이 읽는 동안 '아직 모은 단어가 없어요'와 '단어 추가'를 띄웠다.
//   단어가 555개 있는 계정이었다.
// - 문장 탭은 읽는 동안 '내 문장 0'이라고 적었다.
// - 홈은 서버 답을 기다리느라 12초쯤 앵무새가 아무 말도 못 했다. 문장은 이미
//   이 기기에 받아 둔 것이 있었다.
//
// 실행: flutter test test/features/collection/slow_network_loading_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 읽기가 [gate]를 열 때까지 안 끝나는 서버(느린 인터넷).
class _SlowWords implements WordCloud {
  final gate = Completer<void>();

  @override
  Future<List<MyWord>> load(String ownerId) async {
    await gate.future;
    return [MyWord(id: 'w1', language: '영어', word: 'patience', meaning: '참을성')];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버는 느리지만 이 기기에 받아 둔 단어가 있다.
class _SlowWordsCached extends _SlowWords implements WordCloudCached {
  final cached = [
    MyWord(id: 'w0', language: '영어', word: 'subway', meaning: '지하철'),
  ];

  @override
  Future<List<MyWord>> loadCached(String ownerId) async => cached;
}

DefaultConversationSentence _sentence(String id, String text) =>
    DefaultConversationSentence(
      id: id,
      language: '영어',
      text: text,
      translation: '',
      pronunciation: '',
      topic: '일상',
      addedAt: DateTime(2026, 12, 1),
    );

/// 서버는 느리고, 이 기기에는 받아 둔 문장이 있다.
class _SlowSentences extends SentenceCloudStore {
  _SlowSentences({required this.cached})
      : super(firestore: FakeFirebaseFirestore());

  final List<DefaultConversationSentence> cached;
  final gate = Completer<void>();

  @override
  Future<List<DefaultConversationSentence>> loadCached(String ownerId) async =>
      cached;

  @override
  Future<List<DefaultConversationSentence>> load(String ownerId) async {
    await gate.future;
    return [...cached, _sentence('my-new', 'Fresh from the server')];
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() {
    MyWordStore.cloud = null;
    MySentenceStore.cloud = null;
  });

  testWidgets('단어 탭은 읽는 동안 "아직 모은 단어가 없어요"라고 하지 않는다', (tester) async {
    final cloud = _SlowWords();
    MyWordStore.cloud = cloud;
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(),
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: WordCollectionPreview()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('words-loading')), findsOneWidget);
    expect(find.text('아직 모은 단어가 없어요'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('word-count'))).data,
        isEmpty,
        reason: '읽는 중에 0이라고 적지 않는다');
    // 다 읽었다고 단추 자리가 밀리면 옆 단추를 누르게 된다(12-29 아이폰).
    final buttons = [
      for (final k in ['word-game-picker', 'add-word', 'word-manage'])
        find.byKey(ValueKey(k))
    ];
    final before = [for (final b in buttons) tester.getCenter(b)];
    await tester.tap(buttons.last);
    await tester.pump();
    expect(find.text('시험지 만들기'), findsNothing, reason: '읽는 동안은 안 열린다');

    cloud.gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('words-loading')), findsNothing);
    expect(find.text('patience'), findsOneWidget);
    expect([for (final b in buttons) tester.getCenter(b)], before);
  });

  // 손님 눈 목록 23 '타2'(12-25): '단어를 저장했어요'라면서 10초 가까이 목록에 없었다.
  testWidgets('단어 탭은 받아 둔 것을 바로 보여 주고, 서버 답이 오면 바꾼다', (tester) async {
    final cloud = _SlowWordsCached();
    MyWordStore.cloud = cloud;
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(),
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: WordCollectionPreview()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('subway'), findsOneWidget);

    // 답을 기다리는 사이 하나 저장하면 1초 안에 목록에 든다.
    cloud.cached.add(
        MyWord(id: 'w2', language: '영어', word: 'platform', meaning: '승강장'));
    MyWordStore.revision.value++;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.text('platform'), findsOneWidget);

    cloud.gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('patience'), findsOneWidget);
    expect(find.text('subway'), findsNothing);
  });

  testWidgets('단어가 정말 없으면 읽은 뒤에 빈 화면을 보여 준다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('words-loading')), findsNothing);
    expect(find.text('아직 모은 단어가 없어요'), findsOneWidget);
  });

  testWidgets('홈 앵무새는 서버를 기다리지 않고 받아 둔 문장부터 말한다', (tester) async {
    final cloud =
        _SlowSentences(cached: [_sentence('my-old', 'Already on this phone')]);
    MySentenceStore.cloud = cloud;
    Finder saying(String text) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '앵무새가 이야기해요. $text');

    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: const Scaffold(
          body: SingleChildScrollView(
              child: StagePreviewScreen(embedded: true, accountId: 'me'))),
    )));
    await tester.pump();
    await tester.pump();

    // 서버는 아직 답하지 않았다.
    expect(cloud.gate.isCompleted, isFalse);
    expect(saying('Already on this phone'), findsOneWidget);

    // 서버 답이 오면 새 문장까지 목록에 든다(보던 문장은 그대로 둔다).
    cloud.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(saying('Already on this phone'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('받아 둔 것 읽기는 서버 읽기와 같은 문장을 같은 차례로 돌려준다', () async {
    final store = SentenceCloudStore(firestore: FakeFirebaseFirestore());
    await store.add('me', language: '영어', text: 'First');
    await store.add('me', language: '영어', text: 'Second');
    await store.add('other', language: '영어', text: 'Not mine');

    final cached = await store.loadCached('me');
    final loaded = await store.load('me');
    expect([for (final s in cached) s.text], [for (final s in loaded) s.text]);
    expect(cached.length, 2);
  });

  test('손님은 받아 둔 것 읽기가 그냥 읽기와 같다', () async {
    await MySentenceStore.add('guest', language: '영어', text: 'Guest line');
    expect(
        (await MySentenceStore.loadCached('guest')).single.text, 'Guest line');
  });
}
