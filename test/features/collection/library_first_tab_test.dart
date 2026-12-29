// 클립만 있던 옛 앱(1.0.5)에서 업데이트한 사람의 보관함(손님 눈 목록 29 '누2',
// 12-26).
//
// 보관함은 처음에 문장 탭으로 열린다. 담아 둔 것이 클립뿐인 사람은 텅 빈 문장
// 탭을 보고 클립이 사라진 줄 알 수 있었다. 아직 탭을 고른 적이 없고 클립이 있으면
// 클립 탭으로 연다. 한 번이라도 고르면 그 뒤로는 고른 탭이다.
//
// 실행: flutter test test/features/collection/library_first_tab_test.dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/tab_reselect.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => null;
}

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  @override
  final recent6 = const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late ClipProvider clips;
  late TagFilterProvider tags;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db,
        currentUid: () => null, googleDriveStorageService: _Drive());
    tags = TagFilterProvider(db);
  });

  tearDown(() async {
    AppConfig.libraryTab = 0;
    AppConfig.libraryTabChosen = false;
    CollectionShellScreen.requestedTab.value = null;
    CollectionShellScreen.forgetChips();
    await pumpEventQueue();
    tags.dispose();
    clips.dispose();
    await db.close();
  });

  Future<void> keepClip() => db.into(db.clips).insert(ClipsCompanion.insert(
      title: '옛 클립', filePath: 'media/a.mp4', durationMs: 1000));

  /// 앱을 켜고 보관함을 연다. 고른 탭을 돌려준다.
  Future<int> open(WidgetTester tester, Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    await AppConfig.loadFromPrefs();
    tester.view
      ..physicalSize = const Size(440, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: _Activity()),
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
      ],
      child: MaterialApp(
          theme: AppTheme.light, home: const CollectionShellScreen()),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;
  }

  // 옛 앱(1.0.5)이 남겨 둔 설정. 보관함 탭 이름은 없다.
  const oldApp = <String, Object>{
    'hasSeenIntro': true,
    'autoNext': true,
    'repeatAll': false,
    'segmentLoop': false,
    'themeMode': 1,
  };

  testWidgets('옛 앱에서 클립을 담아 둔 사람은 클립 탭으로 열고, 그 뒤로 기억한다', (tester) async {
    await keepClip();
    expect(await open(tester, oldApp), CollectionShellScreen.clipTab);
    final saved = await SharedPreferences.getInstance();
    expect(saved.getInt('libraryTab'), CollectionShellScreen.clipTab);
  });

  testWidgets('클립이 없으면 문장 탭이다', (tester) async {
    expect(await open(tester, oldApp), CollectionShellScreen.sentenceTab);
  });

  testWidgets('탭을 고른 적이 있으면 클립이 있어도 고른 탭이다', (tester) async {
    await keepClip();
    expect(await open(tester, {...oldApp, 'libraryTab': 0}),
        CollectionShellScreen.sentenceTab);
  });

  // 주제 칩을 골라 두고 홈에 갔다 오면 '전체'로 돌아가 있었다(에뮬레이터, 12-28).
  // 마지막에 본 탭은 기억하면서 그 탭에서 고른 것은 잊었다.
  group('고른 주제 칩', () {
    final shown = ValueNotifier(true);

    String chosen(WidgetTester tester) => tester
        .widget<SentenceFilterRow>(find.byType(SentenceFilterRow).first)
        .category;

    // 보관함을 두 번 만들면 태그 지켜보기를 다시 걸면서 앞의 것을 끊는다. 그
    // 일은 진짜 시간이 흘러야 끝나므로 장면 사이에 흘려 준다(안 그러면 테스트가
    // 끝난 뒤 DB를 닫다가 멈춘다).
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// 보관함을 띄운다. [shown]을 끄면 아래 탭을 바꾼 것처럼 보관함 화면이
    /// 버려지고, 켜면 새로 만들어진다.
    Future<void> openLibrary(WidgetTester tester) async {
      shown.value = true;
      SharedPreferences.setMockInitialValues({...oldApp, 'libraryTab': 0});
      await AppConfig.loadFromPrefs();
      // 주제 칩은 내 문장이 나뉘어 있을 때만 있다.
      await MySentenceStore.add('guest', language: '영어', text: 'Plain');
      await MySentenceStore.add('guest',
          language: '영어', text: 'Boarding pass', topic: '여행');
      tester.view
        ..physicalSize = const Size(440, 1000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ClipProvider>.value(value: clips),
          ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
          ChangeNotifierProvider<ClipActivityProvider>.value(
              value: _Activity()),
          ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, on, __) =>
                on ? const CollectionShellScreen() : const SizedBox(),
          ),
        ),
      ));
      await frames(tester);
    }

    Future<void> leaveAndComeBack(WidgetTester tester) async {
      shown.value = false;
      await frames(tester);
      expect(find.byType(CollectionShellScreen), findsNothing);
      shown.value = true;
      await frames(tester);
    }

    testWidgets('보관함을 떠났다 돌아와도 남는다', (tester) async {
      await openLibrary(tester);
      expect(chosen(tester), allSentenceTopics);
      await tester.tap(find.widgetWithText(ChoiceChip, '여행').first);
      await frames(tester);
      expect(chosen(tester), '여행');

      await leaveAndComeBack(tester);
      expect(chosen(tester), '여행');
    });

    testWidgets('잊으라고 하면 전체부터다', (tester) async {
      await openLibrary(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, '여행').first);
      await frames(tester);
      shown.value = false;
      await frames(tester);

      CollectionShellScreen.forgetChips();
      shown.value = true;
      await frames(tester);
      expect(chosen(tester), allSentenceTopics);
    });
  });

  // 보관함을 한참 내려 보다가 다른 아래 탭에 갔다 오면 맨 위로 돌아가 있었고,
  // 문장 탭을 내리면 단어 탭도 같이 내려갔다(에뮬레이터, 12-28).
  group('보던 자리', () {
    final shown = ValueNotifier(true);

    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> openLibrary(WidgetTester tester) async {
      shown.value = true;
      SharedPreferences.setMockInitialValues({...oldApp, 'libraryTab': 0});
      await AppConfig.loadFromPrefs();
      for (var i = 0; i < 30; i++) {
        await MySentenceStore.add('guest',
            language: '영어', text: 'Sentence number $i', translation: '뜻 $i');
        await MyWordStore.add('guest',
            language: '영어', word: 'word$i', meaning: '낱말 $i');
      }
      tester.view
        ..physicalSize = const Size(440, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ClipProvider>.value(value: clips),
          ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
          ChangeNotifierProvider<ClipActivityProvider>.value(
              value: _Activity()),
          ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, on, __) =>
                on ? const CollectionShellScreen() : const SizedBox(),
          ),
        ),
      ));
      await frames(tester);
    }

    Future<void> leave(WidgetTester tester) async {
      shown.value = false;
      await frames(tester);
    }

    Future<void> comeBack(WidgetTester tester) async {
      shown.value = true;
      await frames(tester);
    }

    double list(WidgetTester tester) => tester
        .state<NestedScrollViewState>(find.byType(NestedScrollView))
        .innerController
        .offset;

    Future<double> scrollDown(WidgetTester tester) async {
      for (var i = 0; i < 2; i++) {
        await tester.dragFrom(const Offset(200, 700), const Offset(0, -500));
        await frames(tester);
      }
      expect(list(tester), greaterThan(300));
      return list(tester);
    }

    testWidgets('떠났다 와도 그대로다', (tester) async {
      await openLibrary(tester);
      final before = await scrollDown(tester);
      await leave(tester);
      await comeBack(tester);
      expect(list(tester), before);
    });

    testWidgets('머리줄을 다 접고 떠났다 와도 탭 줄은 보인다', (tester) async {
      await openLibrary(tester);
      await scrollDown(tester);
      expect(find.text('단어').hitTestable(), findsNothing);
      await leave(tester);
      await comeBack(tester);
      expect(list(tester), greaterThan(300));
      expect(find.text('단어').hitTestable(), findsOneWidget);
    });

    testWidgets('다른 데서 그 탭을 열어 달라고 하면 맨 위부터다', (tester) async {
      await openLibrary(tester);
      await scrollDown(tester);
      await leave(tester);
      CollectionShellScreen.openTab(CollectionShellScreen.sentenceTab);
      await comeBack(tester);
      expect(list(tester), 0);
    });

    testWidgets('홈에서 언어를 바꾸고 오면 맨 위부터다', (tester) async {
      addTearDown(() => AppConfig.homeLanguage = '영어');
      await openLibrary(tester);
      await scrollDown(tester);
      await leave(tester);
      AppConfig.homeLanguage = '일본어';
      await comeBack(tester);
      expect(list(tester), 0);
    });

    testWidgets('문장을 내려도 단어는 맨 위다', (tester) async {
      await openLibrary(tester);
      final before = await scrollDown(tester);
      final tabs =
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!;
      tabs.index = CollectionShellScreen.wordTab;
      await frames(tester);
      expect(list(tester), 0);
      await scrollDown(tester);
      tabs.index = CollectionShellScreen.sentenceTab;
      await frames(tester);
      expect(list(tester), before);
    });

    // 담은 것은 목록 맨 위에 든다. 전에는 내려 둔 채 담으면 '저장했어요'만 뜨고
    // 담은 것은 안 보였다(12-29).
    group('내려 둔 채 담으면', () {
      TabController tabs(WidgetTester tester) =>
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!;

      /// 제목 줄이 보일 만큼 되올려 '+'에서 [title]을 고르고 [opened]를 닫는다.
      Future<void> add(WidgetTester tester, String title, Type opened,
          Future<Object?> Function() save) async {
        final plus = find.byTooltip('새 항목 추가');
        for (var i = 0; i < 8 && plus.hitTestable().evaluate().isEmpty; i++) {
          await tester.dragFrom(const Offset(200, 400), const Offset(0, 60));
          await frames(tester);
        }
        expect(list(tester), greaterThan(100));
        await tester.tap(plus);
        await frames(tester);
        await tester.tap(find.text(title).last);
        await frames(tester);
        final result = await save();
        Navigator.of(tester.element(find.byType(opened))).pop(result);
        await frames(tester);
      }

      Future<Object?> saveWord() async {
        await MyWordStore.add('guest',
            language: '영어', word: 'brand new', meaning: '새');
        return WordAddResult.added;
      }

      Future<Object?> newSentence() async => const AddedSentence(
          language: '영어', text: 'Brand new one', translation: '새 문장');

      testWidgets('단어가 보이게 맨 위로 올리고, 말은 안 한다', (tester) async {
        await openLibrary(tester);
        tabs(tester).index = CollectionShellScreen.wordTab;
        await frames(tester);
        await scrollDown(tester);
        await add(tester, '단어 추가', AddWordSheet, saveWord);
        expect(list(tester), 0);
        expect(find.text('brand new').hitTestable(), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('문장도 같다', (tester) async {
        await openLibrary(tester);
        await scrollDown(tester);
        await add(tester, '문장 추가', AddSentenceScreen, newSentence);
        expect(list(tester), 0);
        expect(find.text('Brand new one').hitTestable(), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('다른 탭에서 담아도 그 탭의 맨 위다', (tester) async {
        await openLibrary(tester);
        tabs(tester).index = CollectionShellScreen.wordTab;
        await frames(tester);
        await scrollDown(tester);
        tabs(tester).index = CollectionShellScreen.sentenceTab;
        await frames(tester);
        await scrollDown(tester);
        await add(tester, '단어 추가', AddWordSheet, saveWord);
        expect(tabs(tester).index, CollectionShellScreen.wordTab);
        expect(list(tester), 0);
        expect(find.text('brand new').hitTestable(), findsOneWidget);
      });

      testWidgets('이미 있던 문장이면 보던 자리에 두고 알린다', (tester) async {
        await openLibrary(tester);
        await scrollDown(tester);
        await add(
            tester,
            '문장 추가',
            AddSentenceScreen,
            () async => const AddedSentence(
                language: '영어', text: 'Sentence number 3', translation: '뜻'));
        expect(list(tester), greaterThan(100));
        expect(find.text(sentenceAlreadySavedMessage), findsOneWidget);
      });
    });
  });

  // 홈·커뮤니티·더보기는 아래 탭을 다시 누르면 맨 위로 올라가는데 보관함만 안
  // 됐다. 문장이 수백 개면 맨 위의 칩과 단추로 돌아가려고 한참 밀어야
  // 했다(에뮬레이터, 12-28).
  group('아래 탭을 다시 누르면', () {
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> openWithSentences(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({...oldApp, 'libraryTab': 0});
      await AppConfig.loadFromPrefs();
      for (var i = 0; i < 30; i++) {
        await MySentenceStore.add('guest',
            language: '영어', text: 'Sentence number $i', translation: '뜻 $i');
      }
      tester.view
        ..physicalSize = const Size(440, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ClipProvider>.value(value: clips),
          ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
          ChangeNotifierProvider<ClipActivityProvider>.value(
              value: _Activity()),
          ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ],
        child: MaterialApp(
            theme: AppTheme.light, home: const CollectionShellScreen()),
      ));
      await frames(tester);
    }

    NestedScrollViewState scroll(WidgetTester tester) =>
        tester.state<NestedScrollViewState>(find.byType(NestedScrollView));

    testWidgets('보관함이면 목록과 머리줄이 맨 위로 올라간다', (tester) async {
      await openWithSentences(tester);
      await tester.drag(find.text('Sentence number 29'), const Offset(0, -900));
      await frames(tester);
      expect(scroll(tester).innerController.offset, greaterThan(100));

      TabReselect.instance.fire(BottomTab.collection);
      await frames(tester);
      expect(scroll(tester).innerController.offset, 0);
      expect(scroll(tester).outerController.offset, 0);
    });

    testWidgets('다른 탭을 다시 누른 것은 듣지 않는다', (tester) async {
      await openWithSentences(tester);
      await tester.drag(find.text('Sentence number 29'), const Offset(0, -900));
      await frames(tester);
      final before = scroll(tester).innerController.offset;
      expect(before, greaterThan(100));

      TabReselect.instance.fire(BottomTab.home);
      await frames(tester);
      expect(scroll(tester).innerController.offset, before);
    });
  });
}
