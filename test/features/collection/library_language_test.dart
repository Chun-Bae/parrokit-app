// 보관함은 고른 학습 언어를 기억한다(안드로이드 점검 12-23).
//
// 문장 탭과 단어 탭이 저마다 '영어'로 시작해서, 일본어를 하는 사람은 보관함을
// 열 때마다 넣어 둔 문장이 안 보이고 언어를 다시 골라야 했다.
//
// 실행: flutter test test/features/collection/library_language_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    AppConfig.homeLanguage = '영어';
    await MySentenceStore.add('guest', language: '영어', text: 'Hello there!');
    await MySentenceStore.add('guest', language: '일본어', text: 'おはよう');
    await MyWordStore.add('guest', language: '영어', word: 'nuance');
    await MyWordStore.add('guest', language: '일본어', word: '電車');
  });
  tearDown(() => AppConfig.homeLanguage = '영어');

  Widget library() => MaterialApp(
        home: Scaffold(
          body: Row(children: [
            Expanded(
              child: SentenceCollectionPreview(
                repository: FirestoreSharedSentenceRepository(
                    firestore: FakeFirebaseFirestore()),
              ),
            ),
            const Expanded(child: WordCollectionPreview()),
          ]),
        ),
      );

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(library());
    await tester.pumpAndSettle();
  }

  testWidgets('문장 탭에서 고른 언어를 단어 탭도 따라오고, 다시 열어도 남는다', (tester) async {
    await open(tester);
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('nuance'), findsOneWidget);

    await tester.tap(find.byType(LearningLanguagePicker).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('일본어').last);
    await tester.pumpAndSettle();
    expect(find.text('おはよう'), findsOneWidget);
    expect(find.text('電車'), findsOneWidget);
    expect(find.text('Hello there!'), findsNothing);

    // 다른 탭에 갔다 온 것(화면이 새로 만들어진다).
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(library());
    await tester.pumpAndSettle();
    expect(find.text('おはよう'), findsOneWidget);
    expect(find.text('電車'), findsOneWidget);

    // 앱을 껐다 켠 것(기기에 적어 둔 값을 다시 읽는다).
    AppConfig.homeLanguage = '영어';
    await AppConfig.loadFromPrefs();
    expect(AppConfig.homeLanguage, '일본어');
  });

  testWidgets('단어 탭에서 골라도 문장 탭이 따라온다', (tester) async {
    await open(tester);
    await tester.tap(find.byType(LearningLanguagePicker).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('일본어').last);
    await tester.pumpAndSettle();
    expect(find.text('電車'), findsOneWidget);
    expect(find.text('おはよう'), findsOneWidget);
  });

  // 공유 문장이 없는 언어(일본어·중국어)에서 화면 가운데가 휑하게 비었다. 처음
  // 에는 빈 자리를 줄였고(12-23), 그 뒤 제목과 안내 한 줄('아직 공유된 문장이
  // 없어요…')까지 뺐다 - 그 언어에서는 늘 떠 있는 빈 칸이었다(군더더기 덜기,
  // 12-28).
  testWidgets('공유 문장이 없으면 둘러보기 줄 없이 언어 고르기 바로 아래에 내 문장이 온다', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SentenceCollectionPreview(
          repository: FirestoreSharedSentenceRepository(
              firestore: FakeFirebaseFirestore()),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('공유 문장 둘러보기'), findsNothing);
    expect(find.textContaining('아직 공유된 문장이'), findsNothing);
    // 내 문장이 없으면 주제 칩도 없다(12-29).
    expect(find.text('전체'), findsNothing);
    final chips = tester.getBottomLeft(find.byType(SentenceFilterRow)).dy;
    final mine = tester.getTopLeft(find.text('내 문장')).dy;
    expect(mine - chips, inInclusiveRange(0, 60));
  });
}
