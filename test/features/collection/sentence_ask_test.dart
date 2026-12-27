// 문장이 왜 이런 뜻인지 궁금한 사람(손님 눈 목록 49 '크3', 12-27).
//
// 전에는 문장 상세에서 물을 길이 없었다. 이제 '물어보기'가 도우미에게 문장과 뜻을
// 함께 보내거나, 커뮤니티 질문에 문장을 미리 적어 준다. 틀리면
// - 도우미가 어느 문장 이야기인지 모른다
// - 쓰다 만 다른 질문이 사라지거나 이 문장을 덮는다
// - 그냥 들어왔다 나가는데 '쓰던 글을 버릴까요?'가 뜬다
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_ask_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/community/question/domain/question_about.dart';
import 'package:parrokit/features/community/question/presentation/question_write_screen.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_text.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser =>
      const AppUser(id: 'me', displayName: '앵무', crackers: 5000);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements AiChatRepository {
  final sent = <(String, String)>[];
  final pending = <Completer<AiChatMessage>>[];

  @override
  Future<AiChatMessage> sendMessage(String text, List<AiChatMessage> history,
      String model, String chatbotMode) {
    sent.add((text, chatbotMode));
    final answer = Completer<AiChatMessage>();
    pending.add(answer);
    return answer.future;
  }

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async => (usedToday: 0, dailyLimit: 30, remainingToday: 30);
}

const _sentence = DefaultConversationSentence(
  id: 'my-1',
  language: '일본어',
  text: 'お疲れ様です。',
  translation: '수고하셨습니다.',
  pronunciation: '오츠카레사마데스',
  topic: '회사',
);

final _word = MyWord(
  id: 'word-1',
  language: '일본어',
  word: '手紙',
  meaning: '편지',
  pronunciation: '테가미',
  example: '手紙を書きました。',
  exampleTranslation: '편지를 썼어요.',
);

void main() {
  late _Chat chat;
  late ChatBotProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    chat = _Chat();
    provider = ChatBotProvider(useCase: SendChatMessageUseCase(chat));
    ChatBotProvider.keep('me', provider);
    addTearDown(ChatBotProvider.forgetKept);
  });

  Future<void> open(WidgetTester tester,
      {String accountId = 'me',
      MyWord? word,
      DefaultConversationSentence sentence = _sentence}) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () => word == null
                ? showSentenceDetails(context,
                    sentence: sentence, accountId: accountId)
                : showWordDetails(context, word: word, accountId: accountId),
            child: const Text('열기'),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.communityQuestionWritePath,
        builder: (_, state) =>
            QuestionWriteScreen(about: state.extra as QuestionAbout?),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>(
      create: (_) => _User(),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String key,
      {String from = 'ask-sentence'}) async {
    await tester.tap(find.byKey(ValueKey(from)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    // 답을 기다리는 점이 계속 움직여 다 멈추지 않는다.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('도우미에게 문장과 뜻을 함께 보내고 답을 그 자리에서 본다', (tester) async {
    provider.updateChatbotMode(chatBotTtsMode);
    await open(tester);
    await ask(tester, 'ask-왜 이런 뜻이에요?');

    expect(chat.sent, [
      ('お疲れ様です。\n수고하셨습니다.\n\n왜 이런 뜻이에요?', chatBotGeneralMode),
    ]);
    chat.pending.single.complete(const AiChatMessage(
        text: '疲れ는 피로라는 뜻이에요.',
        isUser: false,
        remainingToday: 29,
        dailyLimit: 30));
    await tester.pumpAndSettle();
    expect(find.text('疲れ는 피로라는 뜻이에요.'), findsOneWidget);

    // 닫으면 보던 문장으로 돌아온다.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask-sentence')), findsOneWidget);
  });

  testWidgets('앞 물음의 답을 기다리는 중이면 적는 칸에 둔다', (tester) async {
    unawaited(provider.sendMessage('앞 물음'));
    await open(tester);
    await ask(tester, 'ask-언제 쓰는 말이에요?');
    expect(chat.sent, hasLength(1));
    expect(find.widgetWithText(TextField, 'お疲れ様です。\n수고하셨습니다.\n\n언제 쓰는 말이에요?'),
        findsOneWidget);
    chat.pending.single.complete(const AiChatMessage(text: '답', isUser: false));
    await tester.pumpAndSettle();
  });

  testWidgets('커뮤니티 질문에 문장이 적혀 있고, 그냥 나가면 묻지 않는다', (tester) async {
    await open(tester);
    await ask(tester, 'ask-community');
    await tester.pumpAndSettle();
    expect(find.byType(QuestionWriteScreen), findsOneWidget);
    expect(find.text("'お疲れ様です。' 왜 이런 뜻이에요?"), findsOneWidget);
    expect(find.text('お疲れ様です。\n오츠카레사마데스\n수고하셨습니다.\n\n'), findsOneWidget);

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(QuestionWriteScreen), findsNothing);
    expect(find.byKey(const ValueKey('ask-sentence')), findsOneWidget);
  });

  testWidgets('이어 적었으면 나갈 때 묻는다', (tester) async {
    await open(tester);
    await ask(tester, 'ask-community');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '친구에게도 쓰나요?');
    await tester.pump();
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(QuestionWriteScreen), findsOneWidget);
  });

  testWidgets('쓰다 만 다른 질문을 덮지도 지우지도 않는다', (tester) async {
    final kept = jsonEncode({
      'accountId': 'me',
      'draft': {
        'title': '쓰다 만 제목',
        'content': '쓰다 만 내용',
        'reward': 100,
        'days': 3,
        'postId': null,
      },
    });
    SharedPreferences.setMockInitialValues({'write_draft.question': kept});
    await open(tester);
    await ask(tester, 'ask-community');
    await tester.pumpAndSettle();
    expect(find.text('쓰다 만 제목'), findsNothing);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('write_draft.question'), kept);
  });

  testWidgets('로그인하지 않았으면 단추가 없다', (tester) async {
    await open(tester, accountId: guestAccountId);
    expect(find.text('수고하셨습니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-sentence')), findsNothing);
  });

  testWidgets('단어는 언어와 예문까지 함께 보낸다', (tester) async {
    await open(tester, word: _word);
    await ask(tester, 'ask-이 예문에서는 무슨 뜻이에요?', from: 'ask-word');
    expect(chat.sent.single.$1,
        '手紙 (일본어)\n편지\n\n手紙を書きました。\n편지를 썼어요.\n\n이 예문에서는 무슨 뜻이에요?');
    chat.pending.single.complete(const AiChatMessage(text: '답', isUser: false));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask-word')), findsOneWidget);
  });

  testWidgets('커뮤니티 질문에 단어와 예문이 적혀 있다', (tester) async {
    await open(tester, word: _word);
    await ask(tester, 'ask-community', from: 'ask-word');
    await tester.pumpAndSettle();
    expect(find.text("'手紙' 언제 쓰는 단어예요?"), findsOneWidget);
    expect(find.text('手紙\n테가미\n편지\n\n手紙を書きました。\n편지를 썼어요.\n\n'), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask-word')), findsOneWidget);
  });

  testWidgets('로그인하지 않았으면 단어에도 단추가 없다', (tester) async {
    await open(tester, word: _word, accountId: guestAccountId);
    expect(find.text('편지'), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-word')), findsNothing);
  });

  test('뜻도 예문도 없는 단어', () {
    final bare = MyWord(id: 'word-2', language: '영어', word: 'commute');
    expect(wordAskQuestions(bare),
        ['무슨 뜻이에요?', '언제 쓰는 단어예요?', '비슷한 단어와 어떻게 달라요?']);
    expect(wordAskQuestions(_word), isNot(contains('무슨 뜻이에요?')));
    expect(wordAskMessage(bare, '무슨 뜻이에요?'), 'commute (영어)\n\n무슨 뜻이에요?');
  });

  test('뜻이 없는 문장은 무슨 뜻인지부터 묻는다', () {
    const bare = DefaultConversationSentence(
      id: 'my-2',
      language: '영어',
      text: 'Break a leg!',
      translation: '',
      pronunciation: '',
      topic: '일상',
    );
    expect(sentenceAskQuestions(bare).first, '무슨 뜻이에요?');
    expect(sentenceAskMessage(bare, '무슨 뜻이에요?'), 'Break a leg!\n\n무슨 뜻이에요?');
    const about = QuestionAbout(text: 'Break a leg!');
    expect(about.title, "'Break a leg!' 무슨 뜻이에요?");
    expect(about.content, 'Break a leg!\n\n');
  });

  test('긴 문장은 제목에서 줄인다', () {
    final about = QuestionAbout(text: 'a' * 300, translation: '뜻');
    expect(about.title, "'${'a' * 60}…' 왜 이런 뜻이에요?");
    expect(about.content, startsWith('a' * 300));
  });
}
