import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/community/question/domain/question_about.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_text.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart';

/// 문장·단어 상세에서 이 창을 여는 단추.
///
/// 전에는 뜻이 왜 그런지 궁금해도 상세에서 물을 길이 없었다. 도우미는 만들기
/// 화면에, 질문은 커뮤니티 글쓰기에 있어 문장을 외워 옮겨 적어야 했다(손님 눈 목록
/// 49 '크3', 12-27).
const String sentenceAskLabel = '물어보기';

/// 커뮤니티 질문으로 가는 줄.
const String sentenceAskCommunityLabel = '커뮤니티에 질문하기';

/// 도우미에게 바로 물을 수 있는 말.
List<String> sentenceAskQuestions(DefaultConversationSentence sentence) => [
      sentence.translation.trim().isEmpty ? '무슨 뜻이에요?' : '왜 이런 뜻이에요?',
      '언제 쓰는 말이에요?',
      '비슷한 표현은 뭐가 있어요?',
    ];

/// 도우미에게 보낼 말. 문장과 뜻을 함께 보내, 외워 적지 않아도 된다.
String sentenceAskMessage(
  DefaultConversationSentence sentence,
  String question,
) =>
    [
      sentence.text.trim(),
      if (sentence.translation.trim().isNotEmpty) sentence.translation.trim(),
      '',
      question,
    ].join('\n');

/// 단어를 두고 도우미에게 바로 물을 수 있는 말(손님 눈 목록 50 '트3', 12-27).
///
/// 예문이 있으면 그 예문에서의 뜻부터 묻는다. 뜻이 여럿인 단어는 적어 둔 뜻이
/// 예문과 안 맞아 헷갈린다.
List<String> wordAskQuestions(MyWord word) => [
      if (word.meaning.trim().isEmpty) '무슨 뜻이에요?',
      if (word.example.trim().isNotEmpty) '이 예문에서는 무슨 뜻이에요?',
      '언제 쓰는 단어예요?',
      '비슷한 단어와 어떻게 달라요?',
    ];

/// 도우미에게 보낼 말. 한자만으로는 일본어인지 중국어인지 모르니 언어도 적는다.
String wordAskMessage(MyWord word, String question) => [
      '${word.word.trim()} (${word.language})',
      if (word.meaning.trim().isNotEmpty) word.meaning.trim(),
      ..._exampleLines(word),
      '',
      question,
    ].join('\n');

List<String> _exampleLines(MyWord word) => [
      if (word.example.trim().isNotEmpty) ...[
        '',
        word.example.trim(),
        if (word.exampleTranslation.trim().isNotEmpty)
          word.exampleTranslation.trim(),
      ],
    ];

/// 이 문장에 대해 무엇을 물을지 고르게 하고, 고른 곳을 연다.
Future<void> openSentenceAsk(
  BuildContext context, {
  required DefaultConversationSentence sentence,
  required String accountId,
}) =>
    _openAsk(
      context,
      accountId: accountId,
      title: sentence.text,
      questions: sentenceAskQuestions(sentence),
      messageOf: (question) => sentenceAskMessage(sentence, question),
      about: QuestionAbout(
        text: sentence.text,
        translation: sentence.translation,
        pronunciation: sentence.pronunciation,
      ),
    );

/// 이 단어에 대해 무엇을 물을지 고르게 하고, 고른 곳을 연다.
Future<void> openWordAsk(
  BuildContext context, {
  required MyWord word,
  required String accountId,
}) =>
    _openAsk(
      context,
      accountId: accountId,
      title: word.word,
      questions: wordAskQuestions(word),
      messageOf: (question) => wordAskMessage(word, question),
      about: QuestionAbout(
        text: word.word,
        translation: word.meaning,
        pronunciation: word.pronunciation,
        more: _exampleLines(word),
        question: word.meaning.trim().isEmpty ? null : '언제 쓰는 단어예요?',
      ),
    );

Future<void> _openAsk(
  BuildContext context, {
  required String accountId,
  required String title,
  required List<String> questions,
  required String Function(String question) messageOf,
  required QuestionAbout about,
}) async {
  final picked = await showAppSheet<String>(
    context: context,
    builder: (_) => _AskSheet(title: title, questions: questions),
  );
  if (picked == null || !context.mounted) return;
  if (picked == sentenceAskCommunityLabel) {
    await context.push(
      AppRoutes.communityQuestionWritePath,
      extra: about,
    );
    return;
  }
  // 음성 도우미로 바꿔 둔 채였으면 되돌린다. 거기서는 읽을 글 이야기로 답한다.
  final chat = ChatBotProvider.keptFor(accountId)
    ..updateChatbotMode(chatBotGeneralMode);
  await showChatBotSheet(
    context,
    provider: chat,
    initialMessage: messageOf(picked),
  );
}

class _AskSheet extends StatelessWidget {
  const _AskSheet({required this.title, required this.questions});

  final String title;
  final List<String> questions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.texts.titleMedium,
              ),
            ),
            for (final question in questions)
              ListTile(
                key: ValueKey('ask-$question'),
                leading:
                    Icon(Icons.auto_awesome_rounded, color: colors.primary),
                title: Text(question),
                onTap: () => Navigator.pop(context, question),
              ),
            const Divider(height: 16, indent: 16, endIndent: 16),
            ListTile(
              key: const ValueKey('ask-community'),
              leading:
                  Icon(Icons.forum_outlined, color: colors.onSurfaceVariant),
              title: const Text(sentenceAskCommunityLabel),
              onTap: () => Navigator.pop(context, sentenceAskCommunityLabel),
            ),
          ],
        ),
      ),
    );
  }
}
