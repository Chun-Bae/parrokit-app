// 만들기 도우미의 답 신고(손님 눈 목록 34 '시2', 12-26).
//
// Google Play는 AI가 만든 글을 앱 안에서 신고할 수 있어야 한다고 한다. 전에는
// 답이 틀리거나 불쾌해도 알릴 길이 없었다. 남는 모양은 firestore.rules가 받는
// 그대로여야 한다(규칙 쪽은 test_rules/firestore.test.mjs).
//
// 실행: flutter test test/features/content_studio/chat_bot_report_test.dart
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shared/data/community_report_repository.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart';
import 'package:provider/provider.dart';

class _Repo implements AiChatRepository {
  Object? failure;

  @override
  Future<AiChatMessage> sendMessage(
      String text, List<AiChatMessage> history, String m, String mode) async {
    if (failure != null) throw failure!;
    return const AiChatMessage(text: '이상한 답', isUser: false);
  }

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async => (usedToday: 0, dailyLimit: 30, remainingToday: 30);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? currentUser = const AppUser(id: 'alice');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final flag = find.byKey(const ValueKey('chatbot-report'));

  group('단추', () {
    late _Repo repo;
    setUp(() => repo = _Repo());

    Future<void> ask(WidgetTester tester) async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(
              create: (_) =>
                  ChatBotProvider(useCase: SendChatMessageUseCase(repo))),
          ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showChatBotSheet(context),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(flag, findsNothing, reason: '인사말은 앱이 적은 말이다');

      await tester.enterText(find.byType(TextField), '뭐 해?');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
    }

    testWidgets('AI가 한 답에만 있고, 누르면 무엇이 가는지 알리며 사유를 묻는다', (tester) async {
      await ask(tester);
      expect(find.text('이상한 답'), findsOneWidget);
      expect(flag, findsOneWidget);
      expect(find.byTooltip('이 답 신고'), findsOneWidget);

      await tester.tap(flag);
      await tester.pumpAndSettle();
      expect(find.text('물어본 말과 이 답을 운영자에게 보내요.'), findsOneWidget);
      expect(find.text('틀린 내용'), findsOneWidget);
      expect(find.text('스팸·홍보'), findsNothing);

      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chatbot-notice')), findsNothing);
    });

    testWidgets('답을 못 받았다는 말은 신고할 것이 아니다', (tester) async {
      repo.failure = StateError('down');
      await ask(tester);
      expect(flag, findsNothing);
    });
  });

  group('남는 신고', () {
    late FakeFirebaseFirestore firestore;
    late List<String> said;
    late _User user;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      said = [];
      user = _User();
    });

    Future<List<Map<String, dynamic>>> report(WidgetTester tester,
        {String question = '물음', String answer = '답'}) async {
      await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
        value: user,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => reportAiAnswer(
                context: context,
                question: question,
                answer: answer,
                notify: said.add,
                repository: CommunityReportRepository(firestore: firestore),
              ),
              child: const Text('신고 누르기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('신고 누르기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-reason-wrong')));
      await tester.pumpAndSettle();
      final saved = await firestore.collection('reports').get();
      return [for (final d in saved.docs) d.data()];
    }

    testWidgets('물은 말과 답을 규칙이 받는 모양으로 남기고 알린다', (tester) async {
      final saved = (await report(tester)).single..remove('createdAt');
      expect(saved, {
        'reporterId': 'alice',
        'targetType': 'ai',
        'targetAuthorId': '',
        'prompt': '물음',
        'answer': '답',
        'reason': 'wrong',
      });
      expect(said, [reportReceivedMessage]);
    });

    testWidgets('길면 규칙의 한도에서 자르고, 이모지 가운데를 자르지 않는다', (tester) async {
      final saved = (await report(
        tester,
        question: '가' * (aiReportQuestionMax + 5),
        answer: '${'나' * (aiReportAnswerMax - 1)}😀 뒤',
      ))
          .single;
      expect(saved['prompt'], '가' * aiReportQuestionMax);
      expect(saved['answer'], '나' * (aiReportAnswerMax - 1));
    });

    testWidgets('로그인 안 했으면 남기지 않는다', (tester) async {
      user.currentUser = null;
      expect(await report(tester), isEmpty);
      expect(said, hasLength(1));
    });

    test('길이 한도와 사유가 규칙과 같다', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, contains("reportText('prompt', $aiReportQuestionMax)"));
      expect(rules, contains("reportText('answer', $aiReportAnswerMax)"));
      String list(List<ReportReason> reasons) =>
          "reason in [${reasons.map((r) => "'${r.code}'").join(', ')}]";
      expect(rules, contains(list(ReportReason.forAi)));
      expect(rules, contains(list(ReportReason.forPeople)));
    });
  });

  test('신고할 답에는 추천 글도 들어간다', () {
    const message = AiChatMessage(
      text: '이걸 읽어 보세요.',
      isUser: false,
      actionType: chatActionScriptRecommendation,
      actionData: {
        'scripts': ['Good morning.', '이걸 읽어 보세요.']
      },
    );
    expect(message.answer, '이걸 읽어 보세요.\nGood morning.');
  });
}
