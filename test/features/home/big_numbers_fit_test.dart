// 오래 써서 수가 커진 사람의 화면(손님 눈 목록 26 '고2', 12-25).
//
// 문장·단어가 천 개를 넘고 횟수가 다섯 자리가 되면, 오늘 복습 카드의 수가
// '123 / 4'로 갈라지고 머리줄의 단추와 커뮤니티 글의 공감·댓글 수가 화면 밖으로
// 밀렸다. 두 자리 수로 만든 테스트에서는 보이지 않는다. 앱 글꼴로 띄워 수가 한
// 줄에 있는지, 화면 안에 다 들어오는지 본다.
//
// 실행: flutter test test/features/home/big_numbers_fit_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shell/presentation/widgets/community_board_post_tile.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/sentence_history_dashboard.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/word_history_dashboard.dart';
import 'package:parrokit/features/settings/more/presentation/sections/wallet_section.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(
      id: 'u1', parrots: 12345, subParrots: 1200, crackers: 123456);

  @override
  int get coins => 13545;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _post() {
  final firestore = FakeFirebaseFirestore();
  return ChangeNotifierProvider<CommunityProvider>(
    create: (_) => CommunityProvider(
      repository: CommunityRepository(firestore: firestore),
      userService: FirebaseUserService(firestore: firestore),
    ),
    child: CommunityBoardPostTile(
      post: Post(
        id: 'p1',
        postType: 'board',
        category: '자유',
        title: '안녕하세요.',
        content: '잘 부탁드립니다.',
        authorId: 'u2',
        authorNickname: '앵무새와함께공부하는사람',
        snippet: '잘 부탁드립니다.',
        viewCount: 12345,
        likeCount: 1234,
        commentCount: 123,
        createdAt: DateTime(2025, 8, 4),
      ),
    ),
  );
}

void main() {
  late FakeFirebaseFirestore shared;

  setUpAll(() async {
    final loader = FontLoader('IBMPlexSansKR');
    for (final file in Directory('assets/fonts/IBMPlexSansKR')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf'))) {
      loader.addFont(
          file.readAsBytes().then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  setUp(() async {
    shared = FakeFirebaseFirestore();
    await seedSentence(shared, 'x1',
        ownerId: 'mina',
        text: 'To go, please.',
        translation: '포장해 주세요.',
        topic: '카페',
        visibility: 'public',
        likeCount: 12345,
        importCount: 12345);
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    SharedPreferences.setMockInitialValues({
      'parrokit.my_sentences.v1.u1': jsonEncode([
        for (var i = 0; i < 1234; i++)
          {
            'id': 's$i',
            'language': '영어',
            'text': 'Sentence $i',
            'translation': '문장 $i',
            'topic': '내 문장',
          },
      ]),
      'parrokit.my_words.v1.u1': jsonEncode([
        for (var i = 0; i < 1234; i++)
          {'id': 'w$i', 'language': '영어', 'word': 'word$i', 'meaning': '뜻 $i'},
      ]),
      '${SentenceActivityStore.keyPrefix}u1': jsonEncode({
        for (var i = 0; i < 1234; i++)
          's$i': SentenceActivity(
                  listenCount: 19,
                  practiceCount: 10,
                  lastPracticedAt: DateTime.now())
              .toJson(),
      }),
    });
  });

  final cases = <String, Widget Function()>{
    '홈 문장 기록': () => const SentenceHistoryDashboard(
        accountId: 'u1', language: '영어', compact: true),
    '홈 단어 기록': () =>
        const WordHistoryDashboard(accountId: 'u1', language: '영어'),
    '오늘 복습 카드': () => Row(children: [
          for (final n in [478, 1234, 12345])
            Padding(
              padding: const EdgeInsets.all(8),
              child: WordReviewDeck(count: n, onTap: () {}),
            ),
        ]),
    '보관함 문장 탭': () =>
        const SizedBox(height: 860, child: SentenceCollectionPreview()),
    '보관함 단어 탭': () =>
        const SizedBox(height: 860, child: WordCollectionPreview()),
    '둘러보기 카드': () => SizedBox(
        height: 860,
        child: SentenceCollectionPreview(
            repository: FirestoreSharedSentenceRepository(firestore: shared),
            exploreOnly: true)),
    '지갑': () => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16), child: WalletSection()),
    '커뮤니티 글 줄': _post,
  };

  for (final MapEntry(key: name, value: build) in cases.entries) {
    for (final (width, scale) in [
      (411.0, 1.0),
      (360.0, 1.3),
      (320.0, 1.3),
    ]) {
      testWidgets('$name — 폭 $width, 글씨 $scale배', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
          value: _User(),
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(body: SingleChildScrollView(child: build())),
          ),
        ));
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull, reason: '칸을 넘친 곳이 있다');

        var numbers = 0;
        for (final paragraph
            in tester.allRenderObjects.whereType<RenderParagraph>()) {
          final text = paragraph.text.toPlainText();
          // 수만 적은 짧은 글: '1234', '12340회', '앵무새 1234/1234', '1,200개 포함'.
          if (text.length > 18 || !RegExp(r'\d{3}').hasMatch(text)) continue;
          numbers++;
          final lines = {
            for (final box in paragraph.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: text.length)))
              box.top.round(),
          };
          expect(lines, hasLength(1), reason: "'$text'가 여러 줄로 갈라졌다");
        }
        expect(numbers, greaterThan(0), reason: '심은 큰 수가 화면에 없다');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  test('연습한 시간은 한 시간이 넘으면 시간으로 적는다', () {
    expect(practiceTimeLabel(const Duration(seconds: 5)), '5초');
    expect(practiceTimeLabel(const Duration(minutes: 3, seconds: 5)), '3분 5초');
    expect(
        practiceTimeLabel(const Duration(minutes: 59, seconds: 59)), '59분 59초');
    expect(practiceTimeLabel(const Duration(hours: 1)), '1시간');
    expect(practiceTimeLabel(const Duration(minutes: 1234, seconds: 5)),
        '20시간 34분');
  });
}
