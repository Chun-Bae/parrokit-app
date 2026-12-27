// 챗봇 시트에서 모델 고르기가 열리는지 지킨다(5차 430~431).
//
// 기기에서 모델 칩을 눌러도 시트가 뜨지 않고, 닫기 단추와 입력칸까지
// 먹통이었다. 까닭은 **시트를 띄운 Navigator**였다. 스튜디오는 아래 탭 바가
// 없는 화면으로 셈해져(appShellHidesNavBar), 공통 시트가 셸 안쪽
// Navigator에 떴다. 맨 위 Navigator에 띄우니 바로 풀렸다(431에서 확인).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/model_selector_sheet.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';

class _Repo implements AiChatRepository {
  @override
  Future<AiChatMessage> sendMessage(
          String text, List<AiChatMessage> history, String m, String mode) =>
      Completer<AiChatMessage>().future;

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async => (usedToday: 0, dailyLimit: 30, remainingToday: 30);
}

void main() {
  testWidgets('고를 모델이 하나뿐인 동안 모델 칩을 안 보인다', (tester) async {
    final provider = ChatBotProvider(useCase: SendChatMessageUseCase(_Repo()));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: ChangeNotifierProvider.value(
        value: provider,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showChatBotSheet(context),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('만들기 도우미'), findsOneWidget);

    // 고를 수 있는 모델이 하나뿐인데 고르라고 하지 않는다(12-26).
    expect(chatBotModelChoiceEnabled, isFalse);
    expect(find.text('Gemini Flash'), findsNothing);
  });

  test('챗봇 시트는 맨 위 Navigator에 띄운다(5차 431)', () {
    // 셸 안쪽 Navigator에 띄우면 기기에서 시트가 통째로 먹통이 된다.
    final code = File(
            'lib/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    expect(code, contains('rootNavigator: true'));
  });

  test('시트 키를 화면 높이로 정하지 않는다(5차 432)', () {
    // 이 시트만 화면 높이로 자기 키를 정해서, 뜨는 자리보다 커지면
    // 윗부분이 부모 밖으로 나갔다. 보이기는 해도 터치를 못 받는다.
    final code = File(
            'lib/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    expect(code, contains('LayoutBuilder'));
    expect(code, contains('constraints.maxHeight'));
  });

  testWidgets('자리가 좁으면 시트가 그 자리를 넘지 않는다(5차 432)', (tester) async {
    final provider = ChatBotProvider(useCase: SendChatMessageUseCase(_Repo()));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: ChangeNotifierProvider.value(
        value: provider,
        child: Builder(
          builder: (context) => Scaffold(
            // 셸이 아래에 줄을 하나 깔아 자리가 줄어든 상황을 흉내 낸다.
            bottomNavigationBar: const SizedBox(height: 120),
            body: Center(
              child: ElevatedButton(
                onPressed: () => showChatBotSheet(context),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    final sheet = tester.getRect(find.text('만들기 도우미'));
    final screen = tester.getRect(find.byType(MaterialApp));
    expect(sheet.top, greaterThanOrEqualTo(screen.top),
        reason: '시트 머리가 화면 위로 넘어가면 그 부분은 눌리지 않는다');
  });

  // 처음 고른 모델의 이름은 한 곳에서 꺼낸다(정리 잡 반복 292). 기본값,
  // 고르기 시트, 모델 칩이 따로 적다가 한쪽만 바뀌면 체크가 빠진다.
  group('처음 고른 모델(반복 292)', () {
    testWidgets('고르기 시트에서 Flash에 체크가 붙는다', (tester) async {
      final provider =
          ChatBotProvider(useCase: SendChatMessageUseCase(_Repo()));
      expect(provider.selectedModel, chatBotFlashModel);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: ChangeNotifierProvider.value(
          value: provider,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showModelSelectorBottomSheet(context, provider),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      ModelOptionCard card(String title) => tester.widget<ModelOptionCard>(find
          .byWidgetPredicate((w) => w is ModelOptionCard && w.title == title));
      expect(card('Gemini 3.1 Flash-Lite').isSelected, isTrue);
      expect(card('Gemini Pro').isSelected, isFalse);

      // 다른 값으로 바꿨다가 Flash를 누르면 같은 값으로 돌아온다. 열린
      // 고르기 시트는 provider를 지켜보지 않으므로 체크는 다시 보지 않는다.
      provider.updateSelectedModel('other');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gemini 3.1 Flash-Lite'));
      await tester.pumpAndSettle();
      expect(provider.selectedModel, chatBotFlashModel);
    });

    test('챗봇 폴더에서 모델 이름 글자는 선언 한 곳뿐이다', () {
      final owners = <String>[];
      for (final file in Directory('lib/features/content-studio/chat-bot')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final hits = file
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .where((l) => l.contains("'gemini-2.5-flash'"));
        for (final line in hits) {
          owners.add('${file.path}: ${line.trim()}');
        }
      }
      expect(owners, [
        'lib/features/content-studio/chat-bot/presentation/chat_bot_provider.dart: '
            "const String chatBotFlashModel = 'gemini-2.5-flash';",
      ]);
    });
  });
}
