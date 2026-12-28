import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

late FakeFirebaseFirestore firestore;
late FirestoreSharedSentenceRepository repo;

Widget app() => MaterialApp(
    home: Scaffold(body: SentenceCollectionPreview(repository: repo)));

/// 둘러보기 전용 화면. 공유 문장 목록과 저장·좋아요 버튼이 여기 있다.
Widget exploreApp() => MaterialApp(
    home: Scaffold(
        body: SentenceCollectionPreview(repository: repo, exploreOnly: true)));

/// 다른 사람이 공유한 문장 하나를 서버에 넣어 둔다.
Future<void> seedShared() => seedSentence(
      firestore,
      'my-seed',
      ownerId: 'mina',
      authorName: 'Mina',
      text: 'Could I get this to go?',
      translation: '이거 포장해 주실 수 있나요?',
      topic: '카페',
      visibility: 'public',
    );

/// 내 문장 탭에서 주소 가져오기 창을 열고 주소를 입력해 확인까지 누른다.
Future<void> startUrlImport(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('내 문장'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('문장 관리'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('문장 가져오기'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('url-import-input')),
      'https://example.com/sentences.csv');
  await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
}

Widget urlApp(String csv, {Future<Uint8List> Function(Uri)? fetcher}) =>
    MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
      repository: repo,
      urlFetcher:
          fetcher ?? (uri) async => Uint8List.fromList(utf8.encode(csv)),
    )));

/// 기본으로 주던 예시 문장을 없앴으므로(5차) 테스트가 내 문장을 넣어 둔다.
const _seedTexts = ['Hello there!', 'How was your day?'];

String seedId(String text) => MySentenceStore.idFor('영어', text);

/// 예시 문장이 필요한 테스트만 내 문장으로 넣어 둔다.
Future<void> seedSentences() async {
  for (final text in _seedTexts) {
    await MySentenceStore.add('guest', language: '영어', text: text);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    repo = FirestoreSharedSentenceRepository(firestore: firestore);
    MySentenceStore.cloud = null;
  });

  // 처음 온 사람은 '내 문장 0' 아래가 텅 빈 화면을 봤다(안드로이드 점검 12-23).
  testWidgets('문장이 없으면 안내와 추가 단추가 있다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('아직 모은 문장이 없어요'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '문장 추가'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sentence-text')), findsOneWidget);
  });

  testWidgets('문장이 있으면 빈 안내가 없다', (tester) async {
    await seedSentences();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('아직 모은 문장이 없어요'), findsNothing);
  });

  testWidgets('추가한 문장이 내 문장 목록에 나타난다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('문장 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'Brand new sentence');
    await tester.enterText(
        find.byKey(const ValueKey('sentence-translation')), '완전 새로운 문장');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pumpAndSettle();

    expect(
        find.text('Brand new sentence', skipOffstage: false), findsOneWidget);
  });

  testWidgets("남이 올린 문장은 '내 문장'이 아니라 '공유 문장'이라 적는다", (tester) async {
    // 사용자 신고(5차 337): 'Where were we?'가 남의 문장인데 '내 문장'으로 떴다.
    // 직접 적은 문장은 주제가 '내 문장'으로 저장되는데 그 값이 그대로 보였다.
    await seedSentence(
      firestore,
      'mina-own',
      ownerId: 'mina',
      authorName: 'Mina',
      text: 'Where were we?',
      translation: '우리 어디까지 얘기했더라?',
      topic: '내 문장',
      visibility: 'public',
    );
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Where were we?'), 300,
        scrollable: find.byType(Scrollable).first);

    // 338: '직접 쓴 문장'은 보는 사람이 쓴 것처럼 읽히고, 칩을 빼면 그 카드만
    // 비어 어색했다(사용자). '내 문장'과 짝이 되는 '공유 문장'으로 적는다.
    expect(find.text('공유 문장'), findsWidgets);
    expect(find.text('직접 쓴 문장'), findsNothing);
    expect(find.text('내 문장'), findsNothing);
    expect(find.textContaining('Mina'), findsOneWidget);
  });

  testWidgets('저장한 공유 문장은 카드에 내 문장 표시가 붙는다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('saved-chip')), findsNothing);
    await tester.ensureVisible(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('saved-chip'), skipOffstage: false),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('sentence-card-saved'), skipOffstage: false),
        findsOneWidget);
  });

  testWidgets('공개가 취소되면 둘러보기 목록에서 바로 사라진다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    expect(find.text('Could I get this to go?', skipOffstage: false),
        findsOneWidget);
    await repo.unpublish(sentenceId: 'my-seed');
    await tester.pumpAndSettle();
    expect(find.text('Could I get this to go?', skipOffstage: false),
        findsNothing);
  });

  testWidgets('새로고침 버튼으로 새로 공유된 문장을 불러온다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await seedSentence(firestore, 'my-new',
        ownerId: 'kai',
        authorName: 'Kai',
        text: 'Brand new shared line',
        topic: '일상',
        visibility: 'public');
    expect(
        find.text('Brand new shared line', skipOffstage: false), findsNothing);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('refresh-shared')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('refresh-shared')));
    await tester.pumpAndSettle();
    expect(find.text('Brand new shared line', skipOffstage: false),
        findsOneWidget);
  });

  testWidgets('둘러보기에서 저장한 문장이 내 문장에 나타난다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    expect((await MySentenceStore.load('guest')).length, 1);

    // 내 문장은 보관함 문장 탭에 있다.
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Could I get this to go?', skipOffstage: false),
        findsWidgets);
  });

  // 저장한 공유 문장의 앵무새 단추는 루틴을 껐다 켰다 한다. 켜진 것을 다시
  // 켜면 '뺐어요'라고 하면서 실제로는 그대로 남는다(정리 잡 반복 767, 부정 빼기).
  testWidgets('둘러보기 앵무새 단추는 저장한 문장의 루틴을 껐다 켠다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    final saved = (await MySentenceStore.findByText(
        'guest', '영어', 'Could I get this to go?'))!;
    Future<bool> routine() async =>
        (await SentenceActivityStore.load('guest', saved.id)).routineEnabled;
    expect(await routine(), isTrue, reason: '저장하면 루틴에 들어간다');

    await tester.tap(find.byTooltip('앵무새에게 보내기').first);
    await tester.pumpAndSettle();
    expect(await routine(), isFalse);
    expect(find.text('앵무새 루틴에서 뺐어요.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.byTooltip('앵무새에게 보내기').first);
    await tester.pumpAndSettle();
    expect(await routine(), isTrue);
  });

  // 저장하지 않은 문장에서 앵무새를 누르면 먼저 내 문장에 저장하고 루틴을 켠다.
  // 저장 여부를 뒤집으면 저장 없이 '다시 말해줘요'만 알린다(정리 잡 반복 769).
  testWidgets('저장하지 않은 문장에 앵무새를 누르면 저장하고 루틴을 켠다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byTooltip('앵무새에게 보내기').first);
    await tester.pumpAndSettle();
    expect(await MySentenceStore.load('guest'), isEmpty);

    await tester.tap(find.byTooltip('앵무새에게 보내기').first);
    await tester.pumpAndSettle();

    final saved = (await MySentenceStore.findByText(
        'guest', '영어', 'Could I get this to go?'))!;
    expect((await SentenceActivityStore.load('guest', saved.id)).routineEnabled,
        isTrue);
    expect(find.text('앵무새에게 보냈어요.'), findsOneWidget);
  });

  // 상세에서 문장을 고친 결과(정리 잡 반복 780, 부정 빼기). 고치면 알리고 창을
  // 닫고, 같은 문장이 이미 있어 못 고치면 창 안에 알리고 남는다. 이 갈래가
  // 뒤집히면 고쳐 놓고 '고치지 못했어요'라며 남거나, 못 고쳤는데 닫힌다.
  group('상세에서 문장 고치기', () {
    Future<void> editTo(WidgetTester tester, String text,
        {Future<void> Function()? meanwhile}) async {
      await seedSentences();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 문장'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hello there!'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-sentence')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('edit-sentence-text')), text);
      await tester.pump();
      await meanwhile?.call();
      await tester.tap(find.byKey(const ValueKey('save-sentence-edit')));
      await tester.pumpAndSettle();
    }

    testWidgets('고치면 알리고 창을 닫는다', (tester) async {
      await editTo(tester, 'Hello again!');
      expect(find.text('문장을 고쳤어요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-sentence')), findsNothing);
      final texts = [
        for (final s in await MySentenceStore.load('guest')) s.text
      ];
      expect(texts, contains('Hello again!'));
    });

    testWidgets('같은 문장이 이미 있으면 창 안에 알리고 남는다', (tester) async {
      await editTo(tester, 'How was your day?');
      expect(find.text('고치지 못했어요. 같은 문장이 이미 있는지 확인해 주세요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-sentence')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    // 고치는 사이 다른 기기에서 지운 문장에 '같은 문장이 있는지 확인해 주세요'라고
    // 했다(손님 눈 목록 40 '아3').
    testWidgets('그 사이 지운 문장이면 지웠다고 알린다', (tester) async {
      await editTo(tester, 'Hello again!', meanwhile: () async {
        final gone =
            (await MySentenceStore.findByText('guest', '영어', 'Hello there!'))!;
        await MySentenceStore.remove('guest', gone.id);
      });
      expect(find.text('이미 지운 문장이에요.'), findsOneWidget);
      final texts = [
        for (final s in await MySentenceStore.load('guest')) s.text
      ];
      expect(texts, isNot(contains('Hello again!')));
      await tester.pump(const Duration(seconds: 5));
    });
  });

  testWidgets('문장 상세 시트의 마이크 버튼을 눌러도 안전하다', (tester) async {
    await seedSentences();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('듣기'), findsOneWidget);
    // 플러그인이 없는 테스트 환경에서도 예외 없이 동작한다.
    await tester.tap(find.byTooltip('듣기'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('문장 상세에 반복 듣기 단추가 있고 켜고 끌 수 있다', (tester) async {
    // 한 번 듣기만 있어서, 따라 말하려면 계속 눌러야 했다(사용자 요청).
    await seedSentences();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('repeat-sentence')), findsOneWidget);
    expect(find.byTooltip('반복 듣기'), findsOneWidget);

    // 음성 플러그인이 없는 테스트 환경에서도 예외 없이 동작하고,
    // 소리를 낼 수 없으면 까닭을 알린다(토스트는 앱 전역 messenger를 쓴다).
    await tester.tap(find.byKey(const ValueKey('repeat-sentence')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(ttsNotReadyHint, isNotEmpty);
  });

  // 맨 위에 '영어 · 내 문장'이라 적고, 밑에 내 사진과 이름을 또 적었다(12-28).
  for (final (who, authorId, shown) in [
    ('내가 쓴', 'me', findsNothing),
    ('남의 것을 저장한', 'mina', findsOneWidget),
  ]) {
    testWidgets('$who 문장 상세의 이름 줄', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSentenceDetails(context,
                  accountId: 'me',
                  sentence: DefaultConversationSentence(
                    id: 'my-1',
                    language: '영어',
                    text: 'How are you?',
                    translation: '어떻게 지내요?',
                    pronunciation: '',
                    topic: '일상',
                    author: '앵무',
                    authorId: authorId,
                  )),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('How are you?'), findsWidgets);
      expect(find.byKey(const ValueKey('sentence-author')), shown);
      expect(find.text('앵무'), shown);
    });
  }

  testWidgets('문장 상세에 닉네임이 보이고 좋아요가 저장된다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어',
        text: 'Liked sentence',
        translation: '좋아요 문장',
        author: '앵무');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liked sentence'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sentence-author')), findsOneWidget);
    expect(find.text('앵무'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('like-sentence')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('좋아요 취소'), findsOneWidget);
    final id = MySentenceStore.idFor('영어', 'Liked sentence');
    expect((await SentenceActivityStore.load('guest', id)).liked, isTrue);
  });

  testWidgets('좋아요한 문장은 목록에서도 표시가 보인다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Liked sentence', translation: '좋아요 문장');
    await MySentenceStore.add('guest',
        language: '영어', text: 'Plain sentence', translation: '그냥 문장');
    await SentenceActivityStore.setLiked(
        'guest', MySentenceStore.idFor('영어', 'Liked sentence'), true);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();

    // 전에는 상세에서 누른 하트가 저장만 되고 어디에도 안 보여서, 눌러도
    // 달라지는 게 없는 단추였다.
    expect(find.byKey(const ValueKey('sentence-liked-mark')), findsOneWidget);
    expect(find.text('Liked sentence'), findsOneWidget);
    expect(find.text('Plain sentence'), findsOneWidget);
  });

  // 긴 문장 하나가 목록에서 줄 하나를 대여섯 줄로 늘렸다(에뮬레이터, 12-28).
  testWidgets('긴 문장은 목록에서 세 줄까지만 보인다', (tester) async {
    final long = List.filled(30, 'longword').join(' ');
    await MySentenceStore.add('guest',
        language: '영어', text: long, translation: '긴 문장');

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text(long));
    expect(text.maxLines, 3);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('상세에서 좋아요를 누르면 목록 표시가 바로 바뀐다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Liked sentence', translation: '좋아요 문장');

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sentence-liked-mark')), findsNothing);

    await tester.tap(find.text('Liked sentence'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('like-sentence')));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byKey(const ValueKey('like-sentence'))))
        .pop();
    await tester.pumpAndSettle();

    // 전에는 목록이 활동 기록 변화를 듣지 않아서, 앱을 다시 켤 때까지
    // 하트가 안 보였다.
    expect(find.byKey(const ValueKey('sentence-liked-mark')), findsOneWidget);
  });

  testWidgets('둘러보기에는 공유된 문장만 작성자와 함께 나온다', (tester) async {
    await seedSentences();
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('기본'), findsNothing);
    expect(find.text('Hello there!'), findsNothing);
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Mina'), findsOneWidget);
  });

  testWidgets('공유된 문장이 없으면 안내한다', (tester) async {
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shared-message')), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('아직 공유된 문장이 없어요'), findsOneWidget);
  });

  testWidgets('둘러보기 문장을 누르면 상세가 열리고 저장 전에는 루틴·공유 항목이 없다', (tester) async {
    await seedShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Could I get this to go?'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sentence-author')), findsOneWidget);
    expect(find.text('Mina'), findsWidgets);
    expect(find.byKey(const ValueKey('like-sentence')), findsOneWidget);
    expect(find.text(sentenceRoutineSwitchLabel), findsNothing);
    expect(find.byKey(const ValueKey('publish-sentence')), findsNothing);
    // 저장하지 않은 남의 문장에는 내 친밀도·들은 횟수·연습 기록이 보이지 않는다.
    expect(find.byKey(const ValueKey('private-section')), findsNothing);
    expect(find.byKey(const ValueKey('sentence-affinity')), findsNothing);
    expect(find.text('듣기'), findsNothing);
    expect(find.text('따라 말하기'), findsNothing);
    // 대신 내 문장으로 가져오는 버튼이 보이고, 누르면 저장된다.
    expect(find.byKey(const ValueKey('save-shared-sentence')), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const ValueKey('save-shared-sentence')));
    await tester.tap(find.byKey(const ValueKey('save-shared-sentence')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-shared-sentence')), findsNothing);
    final saved = await MySentenceStore.load('guest');
    expect(saved.any((s) => s.text == 'Could I get this to go?'), isTrue);
  });

  // 대소문자만 다른 낱말은 칩 하나(정리 잡 반복 896). 예시 문장에 겹치는 낱말이
  // 없어서 `seen.add(token.toLowerCase())`의 `.toLowerCase()`를 빼도 통과했다 -
  // 그러면 'The'와 'the' 칩이 둘 다 뜬다.
  testWidgets('대소문자만 다른 낱말은 칩을 하나만 단다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'The cat saw the dog');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The cat saw the dog'));
    await tester.pumpAndSettle();
    final first = find.byKey(const ValueKey('pick-word-The'));
    await tester.ensureVisible(first);
    expect(first, findsOneWidget);
    expect(find.byKey(const ValueKey('pick-word-the')), findsNothing);
    expect(find.byKey(const ValueKey('pick-word-dog')), findsOneWidget);
  });

  testWidgets('문장 상세에서 단어를 골라 저장하면 그 문장이 예문으로 붙는다', (tester) async {
    await seedSentences();
    MyWordStore.cloud = null;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    final chip = find.byKey(const ValueKey('pick-word-Hello'));
    await tester.ensureVisible(chip);
    expect(find.byKey(const ValueKey('pick-word-there')), findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    // 어느 단어에 넣을지 먼저 묻는다(2026-12-03). 단어장이 비어 새로 만든다.
    expect(find.byKey(const ValueKey('same-word-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('same-word-add-new')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-example-0')), findsOneWidget);
    // 예문 뜻 칸이 생겨 저장 단추가 화면 밖으로 밀렸다(5차 344).
    await tester.ensureVisible(find.byKey(const ValueKey('save-word')));
    await tester.tap(find.byKey(const ValueKey('save-word')));
    await tester.pumpAndSettle();
    final saved = (await MyWordStore.load('guest')).single;
    expect(saved.word, 'Hello');
    expect(saved.example, 'Hello there!');
    expect(saved.sourceSentenceId, isNotEmpty);
    expect(find.text('단어를 저장했어요.'), findsOneWidget);
    // 담은 낱말의 칩에는 체크가 붙고, 안 담은 칩에는 없다(손님 눈 목록 9 '우').
    // 전에는 칩이 다 똑같아 어느 것을 담았는지 알 길이 없었다.
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-word-saved-Hello')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-word-saved-there')), findsNothing);
  });

  group('문장에서 고른 단어를 어디에 넣을지(2026-12-03)', () {
    /// 'Hello there!' 상세를 열고 낱말 칩을 누른다.
    Future<void> pick(WidgetTester tester, String token) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 문장'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hello there!'));
      await tester.pumpAndSettle();
      final chip = find.byKey(
          ValueKey(token.isEmpty ? 'pick-word-custom' : 'pick-word-$token'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    Future<String> addWord(String word, {String meaning = ''}) async {
      await MyWordStore.add('guest',
          language: '영어', word: word, meaning: meaning);
      return (await MyWordStore.loadFor('guest', '영어'))
          .firstWhere((w) => w.word == word)
          .id;
    }

    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(
          find.byKey(const ValueKey('word-pick-search')), query);
      await tester.pump();
    }

    testWidgets('비슷한 단어가 없어도 늘 창이 뜨고 추천이 없다고 적는다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      await addWord('drive', meaning: '운전하다');
      await pick(tester, 'there');

      expect(find.text("'there' 어디에 넣을까요?"), findsOneWidget);
      expect(find.byKey(const ValueKey('word-pick-no-suggestion')),
          findsOneWidget);
      expect(find.text("'there' 새로 만들기"), findsOneWidget);
    });

    testWidgets('같은 낱말은 검색 아래에 추천으로 뜬다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final id = await addWord('hello', meaning: '안녕');
      await pick(tester, 'Hello');

      expect(find.byKey(const ValueKey('word-pick-suggested')), findsOneWidget);
      expect(find.byKey(ValueKey('same-word-pick-$id')), findsOneWidget);
      expect(find.text('hello · 안녕'), findsOneWidget);
    });

    testWidgets('짐작 못 하는 어형은 내 단어에서 찾아 그 단어에 예문으로 더한다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final drive = await addWord('drive', meaning: '운전하다');
      await addWord('dream');
      await pick(tester, 'there');

      await search(tester, 'dri');
      expect(find.byKey(ValueKey('same-word-pick-$drive')), findsOneWidget);
      expect(find.text('dream'), findsNothing);
      // 찾는 동안에는 추천 줄을 접는다.
      expect(find.byKey(const ValueKey('word-pick-suggested')), findsNothing);

      await tester.tap(find.byKey(ValueKey('same-word-pick-$drive')));
      await tester.pumpAndSettle();

      final saved = (await MyWordStore.loadFor('guest', '영어'))
          .firstWhere((w) => w.id == drive);
      expect(saved.examples.map((e) => e.text), contains('Hello there!'));
      expect(find.text("'drive'에 예문을 더했어요."), findsOneWidget);
      // 새 단어는 만들지 않았다.
      expect(await MyWordStore.loadFor('guest', '영어'), hasLength(2));
    });

    // 가로로 눕힌 폰은 자판이 뜨면 200dp쯤만 남아 제목·칸·단추만으로 넘쳤다
    // (손님 눈 목록 21 '나2', 12-25).
    testWidgets('가로에서 자판을 올리고 찾아도 찾은 단어가 보인다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final drive = await addWord('drive', meaning: '운전하다');
      await pick(tester, 'there');
      tester.view.physicalSize = const Size(914, 411);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 210);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await search(tester, 'dri');
      final field = find.byKey(const ValueKey('word-pick-search'));
      final row = find.byKey(ValueKey('same-word-pick-$drive'));
      for (final finder in [field, row]) {
        expect(tester.getRect(finder).bottom, lessThanOrEqualTo(201));
        expect(finder.hitTestable(), findsOneWidget);
      }
      final add = find.byKey(const ValueKey('same-word-add-new'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      expect(tester.getRect(add).bottom, lessThanOrEqualTo(201));
      expect(tester.takeException(), isNull);
    });

    testWidgets('뜻으로도, 대소문자 없이 찾는다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final drive = await addWord('Drive', meaning: '운전하다');
      await pick(tester, 'there');

      await search(tester, '운전');
      expect(find.byKey(ValueKey('same-word-pick-$drive')), findsOneWidget);
      await search(tester, 'DRIVE');
      expect(find.byKey(ValueKey('same-word-pick-$drive')), findsOneWidget);
      await search(tester, 'zzz');
      expect(find.byKey(const ValueKey('word-pick-none')), findsOneWidget);

      // 다른 검색 칸처럼 한 번에 지운다. 전에는 한 글자씩 지워야 추천으로
      // 돌아갔다(12-28).
      await tester.tap(find.byKey(const ValueKey('word-pick-search-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('word-pick-none')), findsNothing);
      expect(find.byKey(const ValueKey('word-pick-suggested')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('word-pick-search-clear')), findsNothing);
    });

    // 뜻에 든 로마자 대문자(정리 잡 반복 896). 위 테스트는 뜻이 한글뿐이라 뜻 쪽
    // `.toLowerCase()`를 빼도 통과했다 - 그러면 뜻이 'TV'인 단어를 'tv'로 못 찾는다.
    testWidgets('뜻에 든 대문자도 가리지 않고 찾는다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final telly = await addWord('telly', meaning: 'TV');
      await pick(tester, 'there');

      await search(tester, 'tv');
      expect(find.byKey(ValueKey('same-word-pick-$telly')), findsOneWidget);
    });

    // 검색어의 앞뒤 빈칸(정리 잡 반복 887). 위 테스트는 빈칸 없는 검색어만 봐서
    // `_found`·`searching`의 `.trim()`을 빼도 통과했다 - 그러면 ' dri '로는 'drive'를
    // 못 찾고, 빈칸만 쳐도 추천 줄이 접히고 '없어요'가 뜬다.
    testWidgets('검색어의 앞뒤 빈칸은 떼고, 빈칸뿐이면 찾지 않는다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      final drive = await addWord('drive', meaning: '운전하다');
      await pick(tester, 'there');

      await search(tester, '  dri  ');
      expect(find.byKey(ValueKey('same-word-pick-$drive')), findsOneWidget);

      await search(tester, '   ');
      expect(find.byKey(const ValueKey('word-pick-none')), findsNothing);
      expect(find.byKey(const ValueKey('word-pick-no-suggestion')),
          findsOneWidget);
    });

    testWidgets('창을 그냥 닫으면 아무것도 안 바꾼다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      await addWord('drive');
      await pick(tester, 'there');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('same-word-dialog')), findsNothing);
      expect(find.byKey(const ValueKey('word-example-0')), findsNothing);
      expect(
          (await MyWordStore.loadFor('guest', '영어')).single.examples, isEmpty);
    });

    testWidgets('직접 추가도 같은 창을 띄우고 새 단어 만들기를 둔다', (tester) async {
      await seedSentences();
      MyWordStore.cloud = null;
      await pick(tester, '');

      expect(find.text('어느 단어에 넣을까요?'), findsOneWidget);
      expect(find.text('새 단어 만들기'), findsOneWidget);
    });
  });

  testWidgets('내 문장을 누르면 상세가 열린다', (tester) async {
    await seedSentences();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('like-sentence')), findsOneWidget);
    expect(find.text(sentenceRoutineSwitchLabel), findsOneWidget);
    // 이름 아래의 풀이와 '공유해도 공개되지 않아요'는 뺐다(12-28).
    expect(find.textContaining('앵무새가 홈에서'), findsNothing);
    expect(find.textContaining('공개되지 않아요'), findsNothing);
    expect(find.byKey(const ValueKey('private-section')), findsOneWidget);
    expect(find.text('듣기'), findsOneWidget);
    // 따라 말한 적이 없으면 '0회 따라 말하기' 칸만 둔다. 전에는 그 아래에
    // '아직 따라 말해 보지 않았어요'라고 한 번 더 적었다(12-28).
    expect(find.textContaining('아직 따라 말해'), findsNothing);
    expect(find.textContaining('마지막 연습'), findsNothing);
  });

  testWidgets('따라 말한 적이 있으면 마지막 연습 날을 적는다', (tester) async {
    await seedSentences();
    await SentenceActivityStore.incrementPractice(
        'guest', seedId('Hello there!'),
        score: 0.5);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    expect(find.textContaining('마지막 연습'), findsOneWidget);
  });

  testWidgets('친밀도 최고 단계 문장 카드만 금색 테두리가 된다', (tester) async {
    await seedSentences();
    // 한 문장은 하루 6점까지만 쌓인다(5차 566). 날을 바꿔 가며 쌓아
    // 50점(Lv.5 능숙한)을 만든다. 0.5점은 한 번에 2점이다.
    var day = DateTime(2026, 1, 1);
    for (var i = 0; i < 25; i++) {
      await SentenceActivityStore.incrementPractice(
          'guest', seedId('Hello there!'),
          score: 0.5, now: day);
      await SentenceActivityStore.incrementPractice(
          'guest', seedId('Hello there!'),
          score: 0.5, now: day);
      day = day.add(const Duration(days: 1));
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sentence-card-gold')), findsOneWidget);
    expect(find.text('Lv.5 능숙한'), findsOneWidget);
    // 금빛은 최고 단계 문장에만 두른다. 갈래가 뒤집히면 다른 문장이 금빛이
    // 되어도 수는 하나라 위 줄만으로는 몰랐다(정리 잡 반복 778).
    final gold = find.byKey(const ValueKey('sentence-card-gold'));
    expect(find.descendant(of: gold, matching: find.text('Hello there!')),
        findsOneWidget);
    expect(find.descendant(of: gold, matching: find.text('How was your day?')),
        findsNothing);
  });

  testWidgets('주소에서 받은 문장을 목록으로 보여주고 고른 문장만 가져온다', (tester) async {
    Uri? requested;
    await tester.pumpWidget(urlApp('', fetcher: (uri) async {
      requested = uri;
      return Uint8List.fromList(
          utf8.encode('문장,뜻\nSee you soon,곧 봐요\nHello,안녕\nTake care,몸조심해요\n'));
    }));
    await startUrlImport(tester);
    await tester.pumpAndSettle();

    expect(requested, Uri.parse('https://example.com/sentences.csv'));
    // 아직 등록되지 않고 목록에서 고른다.
    expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
    expect(find.text('가져올 문장 3개'), findsOneWidget);
    expect(find.text('3개 가져오기'), findsOneWidget);
    expect((await MySentenceStore.load('guest')), isEmpty);

    // 하나를 빼면 2개만 가져온다.
    await tester.tap(find.byKey(const ValueKey('import-item-1')));
    await tester.pump();
    expect(find.text('2개 가져오기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('import-summary')), findsOneWidget);
    expect(find.text('2개를 가져왔어요.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-done')));
    await tester.pumpAndSettle();

    final saved = (await MySentenceStore.load('guest')).map((e) => e.text);
    expect(saved, containsAll(['See you soon', 'Take care']));
    expect(saved, isNot(contains('Hello')));
    expect(find.textContaining('2개를 가져왔어요'), findsOneWidget);
  });

  testWidgets('옮기기가 끝난 뒤 취소하면 방금 가져온 문장이 모두 사라진다', (tester) async {
    await tester
        .pumpWidget(urlApp('문장,뜻\nSee you soon,곧 봐요\nTake care,몸조심해요\n'));
    await startUrlImport(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    expect((await MySentenceStore.load('guest')).length, 2);

    await tester.tap(find.byKey(const ValueKey('import-undo')));
    await tester.pumpAndSettle();
    expect(await MySentenceStore.load('guest'), isEmpty);
    // 닫히지 않고 고르는 목록으로 돌아가서 URL이나 파일을 다시 고르지 않아도 된다.
    expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
    expect(find.text('2개 가져오기'), findsOneWidget);

    // 하나만 빼고 다시 가져온다.
    await tester.tap(find.byKey(const ValueKey('import-item-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-done')));
    await tester.pumpAndSettle();
    expect((await MySentenceStore.load('guest')).map((e) => e.text),
        ['See you soon']);
  });

  testWidgets('이미 있는 문장은 목록에서 제외되고 가져오기 전에 취소할 수 있다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'See you soon', translation: '곧 봐요');
    await tester
        .pumpWidget(urlApp('문장,뜻\nSee you soon,곧 봐요\nTake care,몸조심해요\n'));
    await startUrlImport(tester);
    await tester.pumpAndSettle();
    expect(find.text('1개 가져오기'), findsOneWidget);
    expect(find.textContaining('이미 있어요'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('import-cancel')));
    await tester.pumpAndSettle();
    expect((await MySentenceStore.load('guest')).length, 1);
  });

  // 화면 크기와 글씨를 모두 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서 '내 문장'
  // 줄의 '문장 관리' 단추가 화면 밖으로 밀려나 누를 수 없었다(손님 눈
  // 목록 10 '푸', 12-24 에뮬레이터).
  testWidgets('좁고 글씨가 커도 내 문장 줄의 단추가 화면 안에 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 711);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // 테스트 글꼴은 진짜 글꼴보다 넓고 높아서, 높이가 정해진 위쪽 둘러보기 줄이
    // 아래로 넘친다(진짜 화면에서는 안 넘치는 것을 12-24 에뮬레이터로 봄). 그
    // 넘침은 여기서 보려는 것이 아니다 - 단추 자리는 아래에서 숫자로 잰다.
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);

    await seedSentences();
    await tester.pumpWidget(urlApp(''));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();

    for (final tip in ['문장 추가', '문장 관리']) {
      final box = tester.getRect(find.byTooltip(tip));
      expect(box.left, greaterThanOrEqualTo(0), reason: tip);
      expect(box.right, lessThanOrEqualTo(320), reason: tip);
    }
    // 밀려난 단추는 눌러도 메뉴가 안 열렸다.
    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    expect(find.text('문장 가져오기'), findsOneWidget);
  });

  // 커뮤니티 '문장' 탭의 정렬 줄. 전에는 왼쪽에 안내 글('저장해서 내 문장으로
  // 연습해요')이 있었고, 화면·글씨를 가장 크게 한 폰에서 칩 옆 좁은 틈에 세 줄로
  // 꺾였다(손님 눈 목록 11 '르', 12-24). 그 글은 뺐다(군더더기 덜기, 12-28).
  testWidgets('둘러보기에 안내 글은 없고, 좁고 글씨가 커도 정렬 칩과 새로고침이 화면 안에 있다', (tester) async {
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // 테스트 글꼴이 넓어 다른 줄이 넘친다. 여기서는 이 줄의 자리만 잰다.
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);

    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();

    expect(find.text('저장해서 내 문장으로 연습해요'), findsNothing);
    final popular = tester.getRect(find.widgetWithText(ChoiceChip, '인기'));
    final latest = tester.getRect(find.widgetWithText(ChoiceChip, '최신'));
    final refresh =
        tester.getRect(find.byKey(const ValueKey('refresh-shared')));
    expect(popular.left, greaterThanOrEqualTo(0));
    expect(latest.left, greaterThanOrEqualTo(popular.right));
    expect(refresh.left, greaterThanOrEqualTo(latest.right));
    expect(refresh.right, lessThanOrEqualTo(320));
    // 한 줄에 있다.
    expect(latest.center.dy, closeTo(popular.center.dy, 1));
  });

  // 받다가 실패하면 창은 이미 닫혀 있다. 전에는 메뉴를 다시 열고 주소를 처음부터
  // 다시 적어야 했다(손님 눈 목록 8 '누', 12-24 에뮬레이터).
  testWidgets('주소에서 가져오지 못하면 다시 열 때 그 주소가 적혀 있다', (tester) async {
    await seedSentences();
    await tester.pumpWidget(
        urlApp('', fetcher: (uri) async => throw StateError('받지 못함')));
    await startUrlImport(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('url-import-input')), findsNothing,
        reason: '창은 닫혔다');

    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('문장 가져오기'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('url-import-input')))
            .controller!
            .text,
        'https://example.com/sentences.csv');
    // 토스트 타이머가 남지 않게 흘려보낸다.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('주소에서 가져오는 동안 진행 창이 보이고 끝나면 닫힌다', (tester) async {
    final download = Completer<Uint8List>();
    await tester.pumpWidget(urlApp('', fetcher: (uri) => download.future));
    await startUrlImport(tester);
    await tester.pump();
    expect(find.byKey(const ValueKey('import-progress')), findsOneWidget);
    expect(find.textContaining('파일을 받는 중'), findsOneWidget);

    download
        .complete(Uint8List.fromList(utf8.encode('문장,뜻\nSee you soon,곧 봐요\n')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-progress')), findsNothing);
    expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
  });

  testWidgets('중첩된 내비게이터 안에서 가져와도 진행 창만 닫히고 화면은 남는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Navigator(
      onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => SentenceCollectionPreview(
                repository: repo,
                urlFetcher: (uri) async => Uint8List.fromList(
                    utf8.encode('문장,뜻\nSee you soon,곧 봐요\n')),
              )),
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('문장 가져오기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('url-import-input')),
        'https://example.com/sentences.csv');
    await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-progress')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-done')));
    await tester.pumpAndSettle();
    expect(find.byType(SentenceCollectionPreview), findsOneWidget);
    expect(find.text('See you soon', skipOffstage: false), findsOneWidget);
  });

  testWidgets('https가 아닌 주소는 내려받지 않고 안내한다', (tester) async {
    var called = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
      repository: repo,
      urlFetcher: (uri) async {
        called = true;
        return Uint8List(0);
      },
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('문장 가져오기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('url-import-input')),
        'http://example.com/a.csv');
    await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
    await tester.pumpAndSettle();
    expect(called, isFalse);
    // 창을 닫지 않고 주소 칸 아래에 알린다(손님 눈 목록 8 '누'). 전에는 창을
    // 닫고 알림만 띄워, 주소를 처음부터 다시 적어야 했다.
    expect(find.text('https 주소만 쓸 수 있어요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('url-import-input')), findsOneWidget);
  });

  testWidgets('문장 상세에서 메모를 쓰면 저장되고 다시 열면 보인다', (tester) async {
    await seedSentences();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    final memo = find.byKey(const ValueKey('sentence-memo'));
    await tester.ensureVisible(memo);
    await tester.enterText(memo, '  인사할 때 쓰기  ');
    await tester.pump(const Duration(seconds: 1));
    final saved =
        await SentenceActivityStore.load('guest', seedId('Hello there!'));
    expect(saved.memo, '인사할 때 쓰기');
    // 지우면 메모도 사라진다.
    await tester.enterText(memo, '');
    await tester.pump(const Duration(seconds: 1));
    expect(
        (await SentenceActivityStore.load('guest', seedId('Hello there!')))
            .memo,
        '');
  });
  // 저장해 둔 메모를 열 때 채운다(정리 잡 반복 908). 위 테스트는 이름과 달리 다시
  // 열어 보지 않아서, '칸이 비었을 때만 불러온 메모를 넣는다'를 뒤집어도 통과했다 -
  // 그러면 문장을 열 때 적어 둔 메모가 빈칸으로 보인다.
  testWidgets('적어 둔 메모가 있으면 문장 상세의 메모 칸에 보인다', (tester) async {
    await seedSentences();
    await SentenceActivityStore.setMemo(
        'guest', seedId('Hello there!'), '인사할 때 쓰기');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();
    final memo = find.byKey(const ValueKey('sentence-memo'));
    await tester.ensureVisible(memo);
    expect(tester.widget<TextField>(memo).controller!.text, '인사할 때 쓰기');
  });

  // 내보내기의 '문장이 없어요' 판단(정리 잡 반복 909). 내보내기를 여는 테스트가
  // 없어서 두 `mine.isEmpty`를 뒤집어도 통과했다 - 그러면 문장이 있는데 '내보낼
  // 문장이 없어요'로 막히고, 없을 때 양식 고르는 창이 뜬다.
  Future<void> openExport(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('문장 내보내기'));
    await tester.pumpAndSettle();
  }

  testWidgets('내 문장이 있으면 내보낼 양식을 묻고, 골라도 없다고 하지 않는다', (tester) async {
    await seedSentences();
    await openExport(tester);
    expect(find.byKey(const ValueKey('export-format-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('export-csv')));
    await tester.pumpAndSettle();
    expect(find.text('내보낼 문장이 없어요.'), findsNothing);
  });

  testWidgets('내 문장이 없으면 양식을 묻지 않고 없다고 한다', (tester) async {
    await openExport(tester);
    expect(find.byKey(const ValueKey('export-format-dialog')), findsNothing);
    expect(find.text('내보낼 문장이 없어요.'), findsOneWidget);
  });

  testWidgets('메모는 다른 활동 기록을 지우지 않는다', (tester) async {
    await seedSentences();
    await SentenceActivityStore.incrementPractice(
        'guest', seedId('Hello there!'));
    await SentenceActivityStore.setMemo('guest', seedId('Hello there!'), '메모');
    final activity =
        await SentenceActivityStore.load('guest', seedId('Hello there!'));
    expect(activity.memo, '메모');
    expect(activity.practiceCount, 1);
  });

  test('가져간 사람 수는 사람마다 한 번만 올라가고 원작자는 세지 않는다', () async {
    await seedShared();
    Future<int> count() async =>
        ((await firestore.collection('sentences').doc('my-seed').get())
                .data()!['importCount'] as num)
            .toInt();
    expect(
        await repo.recordImport(sharedId: 'my-seed', viewerId: 'u2'), isTrue);
    expect(await count(), 1);
    // 같은 사람이 다시 가져가도 늘지 않는다.
    expect(
        await repo.recordImport(sharedId: 'my-seed', viewerId: 'u2'), isFalse);
    expect(await count(), 1);
    expect(
        await repo.recordImport(sharedId: 'my-seed', viewerId: 'u3'), isTrue);
    expect(await count(), 2);
    // 원작자 본인은 세지 않는다.
    expect(await repo.recordImport(sharedId: 'my-seed', viewerId: 'mina'),
        isFalse);
    expect(await count(), 2);
    // 없는 문장은 세지 않는다.
    expect(await repo.recordImport(sharedId: 'nope', viewerId: 'u2'), isFalse);
  });

  testWidgets('둘러보기 카드에 가져간 사람 수가 보인다', (tester) async {
    await seedSentence(
      firestore,
      'my-popular',
      ownerId: 'mina',
      authorName: 'Mina',
      text: 'See you around!',
      translation: '또 봐요!',
      visibility: 'public',
      importCount: 7,
    );
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('See you around!'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('shared-import-count')), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    // 화면 읽기에는 숫자만이 아니라 무슨 수인지도 나온다(손님 눈 목록 6 '노').
    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('가져간 사람 수 7')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('좋아요 0')), findsWidgets);
    handle.dispose();
  });

  // 공감 많은 순(정리 잡 반복 898). 공유 문장이 하나뿐인 테스트만 있어서 화면의
  // `likeCount` 정렬 두 곳을 거꾸로 해도 통과했다 - 그러면 둘러보기 '인기순'과 문장
  // 탭의 둘러보기 한 줄이 공감 적은 문장부터 보인다.
  Future<void> seedTwoShared() async {
    await seedSentence(firestore, 'low',
        ownerId: 'mina',
        text: 'Few likes here',
        visibility: 'public',
        likeCount: 1);
    await seedSentence(firestore, 'high',
        ownerId: 'mina',
        text: 'Many likes here',
        visibility: 'public',
        likeCount: 9);
  }

  testWidgets('둘러보기 인기순은 공감 많은 문장이 위에 온다', (tester) async {
    await seedTwoShared();
    await tester.pumpWidget(exploreApp());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Many likes here')).dy,
        lessThan(tester.getTopLeft(find.text('Few likes here')).dy));
  });

  testWidgets('문장 탭 둘러보기 한 줄도 공감 많은 문장이 앞에 온다', (tester) async {
    await seedTwoShared();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Many likes here')).dx,
        lessThan(tester.getTopLeft(find.text('Few likes here')).dx));
  });

  testWidgets('문장 탭은 둘러보기 한 줄과 내 문장을 함께 보여준다', (tester) async {
    await seedSentences();
    await seedShared();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    // 둘러보기 한 줄에 공유 문장이 보이고, 전체 버튼이 있다.
    expect(find.text('Could I get this to go?'), findsOneWidget);
    expect(find.byKey(const ValueKey('open-explore')), findsOneWidget);
    // 예전 "내 문장 / 둘러보기" 전환과 앵무새 배너는 없다.
    expect(find.text('앵무새가 말할 문장'), findsNothing);
    await tester.scrollUntilVisible(find.text('Hello there!'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Hello there!'), findsOneWidget);
  });

  /// 이 문장 줄 안의 동작 버튼. 동작 칸은 모든 줄 뒤에 깔려 있어서 줄로 좁힌다.
  Finder rowAction(String sentence, String label) => find.descendant(
      of: find.ancestor(
          of: find.text(sentence), matching: find.byType(SwipeActionTile)),
      matching: find.text(label));

  testWidgets('내 문장을 밀면 앵무새 끄기와 삭제를 할 수 있다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Swipe me', translation: '밀어 봐');
    final id = MySentenceStore.idFor('영어', 'Swipe me');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Swipe me'), 300,
        scrollable: find.byType(Scrollable).first);

    // 다 켜져 있을 때는 '앵무새 N/N'을 적지 않는다. 옆의 '내 문장 N'과 같은 수다
    // (군더더기 덜기, 12-28).
    final parrotCount = find.textContaining(RegExp(r'앵무새 \d+/\d+'));
    expect(parrotCount, findsNothing);

    await tester.drag(find.text('Swipe me'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(rowAction('Swipe me', '앵무새 끄기'));
    await tester.pumpAndSettle();
    expect((await SentenceActivityStore.load('guest', id)).routineEnabled,
        isFalse);
    // 하나라도 끄면 몇 개가 켜져 있는지 보인다.
    expect(parrotCount, findsOneWidget);

    await tester.drag(find.text('Swipe me'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(rowAction('Swipe me', '앵무새 켜기'), findsOneWidget);
    await tester.tap(rowAction('Swipe me', '지우기'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '지우기'));
    await tester.pumpAndSettle();
    expect(
        (await MySentenceStore.load('guest')).any((s) => s.id == id), isFalse);
  });
}
