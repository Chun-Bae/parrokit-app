import 'dart:async';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart'
    show kVideoStudioEnabled;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../domain/entities/ai_chat_message.dart';
import '../domain/usecases/send_chat_message_usecase.dart';
import '../data/data_sources/ai_chat_remote_data_source.dart';
import '../data/repositories/ai_chat_repository_impl.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'chat_bot_text.dart';

/// 답을 가져오지 못했을 때 말풍선에 적는 말(5차 437).
/// 전에는 '잘 되지 않았어요'라 무엇이 안 됐는지 알 수 없었다.
const String chatBotAnswerFailedMessage = '답을 가져오지 못했어요. 다시 해 주세요.';

/// 챗봇이 처음 고르고 있는 모델의 내부 값.
///
/// 서버는 Flash-Lite만 쓰고(5차), 이 값은 고른 칸 표시와 서버에 넘기는
/// 이름으로 남는다. 기본값·고르기 시트·모델 칩 세 곳이 글자를 따로 적고
/// 있었다(정리 잡 반복 292). 한 곳만 바꾸면 기본 모델에 체크가 안 붙고
/// 칩은 'Gemini Pro'로 읽힌다.
const String chatBotFlashModel = 'gemini-2.5-flash';

/// 모델을 고르게 할지. 서버는 한 모델만 쓰고, 고르는 창의 나머지 하나는 늘
/// 잠겨 있었다. 구독한 사람에게도 '유료 플랜 전용 · 출시 후'라고 떴다(12-26).
/// 고를 것이 둘이 되면 켠다.
const bool chatBotModelChoiceEnabled = false;

class ChatBotProvider extends ChangeNotifier {
  static ChatBotProvider? _kept;
  static String? _keptOwner;

  /// 앱이 켜져 있는 동안 이어 쓰는 대화. 계정이 바뀌면 새로 시작한다.
  ///
  /// 전에는 제작 화면마다 새로 만들어, 받은 답을 두고 나갔다 오면 대화가 다
  /// 사라졌다(12-26). 화면이 버리지 않게 `ChangeNotifierProvider.value`로 준다.
  static ChatBotProvider keptFor(String? owner) {
    final kept = _kept;
    if (kept != null && _keptOwner == owner) return kept;
    _keptOwner = owner;
    return _kept = ChatBotProvider();
  }

  @visibleForTesting
  static void forgetKept() => _kept = null;

  @visibleForTesting
  static void keep(String? owner, ChatBotProvider provider) {
    _keptOwner = owner;
    _kept = provider;
  }

  late final SendChatMessageUseCase _sendMessageUseCase;

  final List<AiChatMessage> _messages = [
    AiChatMessage(
      text: chatBotGreeting(chatBotGeneralMode),
      isUser: false,
      chatbotMode: chatBotGeneralMode,
    ),
  ];

  String _selectedModel = chatBotFlashModel;
  String get selectedModel => _selectedModel;

  /// 영상 만들기로 갈 수 있는지. 숨긴 동안에는 답이 그리로 보내려 해도 안 간다.
  final bool videoEnabled;

  ChatBotProvider({
    SendChatMessageUseCase? useCase,
    this.videoEnabled = kVideoStudioEnabled,
  }) {
    // 임시 의존성 주입 (차후 get_it 등으로 교체 가능)
    _sendMessageUseCase = useCase ??
        SendChatMessageUseCase(
          AiChatRepositoryImpl(AiChatRemoteDataSource()),
        );
  }

  List<AiChatMessage> get messages => _messages;

  bool _isTyping = false;
  bool get isTyping => _isTyping;

  /// 적다 만 말. 시트를 닫았다 열어도 남는다.
  String draft = '';

  /// 이 대화에서 아직 아무것도 안 물었는지.
  bool get isFresh => !_isTyping && !_messages.any((m) => m.isUser);

  /// 오늘 남은/전체 채팅 횟수. 첫 응답을 받기 전에는 서버 기본 한도(30)로 표시한다.
  ///
  /// 그 한도는 저장소의 [chatbotDailyLimitFallback]이 서버와 맞춰 들고 있다.
  /// 여기 둘은 `30`을 따로 적고 있었다(정리 잡 반복 293).
  int _remainingChatsToday = chatbotDailyLimitFallback;
  int get remainingChatsToday => _remainingChatsToday;

  int _dailyChatLimit = chatbotDailyLimitFallback;
  int get dailyChatLimit => _dailyChatLimit;

  /// 서버에서 실제 값을 받아 본 적이 있는지(5차 456).
  ///
  /// 못 받으면 위 둘은 기본값 30 그대로다. 전에는 화면이 그 기본값을
  /// 실제 숫자처럼 '오늘 사용량 30/30'이라고 적어서, 조회가 실패한 줄
  /// 모르고 **지어낸 숫자를 읽게 했다**.
  bool _usageKnown = false;
  bool get usageKnown => _usageKnown;

  /// 오늘 몇 번 썼는지. 아직 모르면 null.
  int? get usedChatsToday =>
      _usageKnown ? _dailyChatLimit - _remainingChatsToday : null;

  /// 오늘 횟수를 다 썼는지. 아직 모르면 false.
  bool get usedUp => _usageKnown && _remainingChatsToday <= 0;

  /// 서버에서 실제 사용량을 아직 못 받아온 상태인지 여부.
  bool _isUsageLoading = true;
  bool get isUsageLoading => _isUsageLoading;

  /// 서버가 대답하지 않을 때 기다릴 시간. 이 시간이 지나면 조회를 접는다.
  ///
  /// 전에는 기다림에 끝이 없었다. 서버가 대답하지 않으면 시트 맨 위
  /// 사용량 줄이 **영영 도는 동그라미**로 남았다(5차 429). 목소리 목록에서
  /// 고친 것과 같은 결함이다(395).
  /// 기다릴 시간은 앱이 쓰는 한 곳에서 가져온다(5차 454). 여기만 8초라
  /// 서버가 깨어나는 첫 호출에서 거의 늘 접혔다.
  static const usageTimeout = shortCallTimeout;

  /// 시트를 열 때 채팅을 보내지 않고 오늘 사용량만 조회해 배지에 반영한다.
  ///
  /// 한 번 접히면 조용히 한 번 더 묻는다(5차 455). 서버가 쉬다 깨는 첫
  /// 호출은 기다릴 시간을 넘기고, 두 번째는 1초 안에 돌아온다. 뜻 채우기
  /// 쪽에서 먼저 같은 처리를 했다(454).
  /// 서버가 알려 줬으면 true.
  Future<bool> fetchDailyUsage() async {
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final usage = await _sendMessageUseCase.repository
              .fetchUsage()
              .timeout(usageTimeout);
          _remainingChatsToday = usage.remainingToday;
          _dailyChatLimit = usage.dailyLimit;
          _usageKnown = true;
          return true;
        } on TimeoutException catch (e) {
          AppLogger.w('[Chatbot][Provider] 남은 횟수 조회 실패: $e');
          // 첫 번째면 서버가 깨어났을 테니 한 번 더 묻는다.
        }
      }
    } catch (e) {
      // 남은 횟수를 못 읽어도 대화는 할 수 있다.
      AppLogger.w('[Chatbot][Provider] 남은 횟수 조회 실패: $e');
    } finally {
      _isUsageLoading = false;
      notifyListeners();
    }
    return false;
  }

  /// 이 Provider는 콘텐츠 제작 화면에서 만들어지고 화면을 떠나면 dispose된다.
  /// 생성·조회가 도는 중에 떠나면 dispose 뒤에 notifyListeners가 불린다.
  /// debug 빌드에서는 ChangeNotifier의 assert에 걸려 빨간 화면이 뜨고,
  /// release에서는 조용히 넘어간다. 개발 중에만 터지는 종류라 더 늦게 보인다.
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void updateSelectedModel(String model) {
    if (_selectedModel != model) {
      _selectedModel = model;
      notifyListeners();
    }
  }

  String _chatbotMode = chatBotGeneralMode;
  String get chatbotMode => _chatbotMode;

  void updateChatbotMode(String mode) {
    if (_chatbotMode != mode) {
      _chatbotMode = mode;
      notifyListeners();
    }
  }

  bool _hasPendingRouting = false;
  bool get hasPendingRouting => _hasPendingRouting;

  void consumePendingRouting() {
    if (_hasPendingRouting) {
      _hasPendingRouting = false;
      notifyListeners();
    }
  }

  List<Map<String, String>>? _pendingVideoRecommendations;
  List<Map<String, String>>? get pendingVideoRecommendations =>
      _pendingVideoRecommendations;

  void consumeVideoRecommendations() {
    if (_pendingVideoRecommendations != null) {
      _pendingVideoRecommendations = null;
      notifyListeners();
    }
  }

  /// 대화를 새로 시작할 때마다 1씩 늘린다. 답을 기다리는 사이 새로 시작하면
  /// 예전 대화의 답이 새 대화에 끼어들고 모드·추천까지 바꿨다(5차).
  int _conversation = 0;

  void resetChatbot() {
    _conversation++;
    _isTyping = false;
    _chatbotMode = chatBotGeneralMode;
    _hasPendingRouting = false;
    _pendingVideoRecommendations = null;
    _messages.clear();
    _messages.insert(
      0,
      AiChatMessage(
        text: chatBotGreeting(chatBotGeneralMode),
        isUser: false,
        chatbotMode: chatBotGeneralMode,
      ),
    );
    notifyListeners();
  }

  /// 못 받은 답 [failed]의 물음을 그대로 다시 보낸다.
  Future<void> retry(AiChatMessage failed) async {
    final at = _messages.indexOf(failed);
    if (_isTyping || at < 0 || at + 1 >= _messages.length) return;
    final question = _messages[at + 1];
    if (!question.isUser) return;
    _messages.removeRange(at, at + 2);
    await sendMessage(question.text);
  }

  /// 서버에 보낼 지난 대화. 못 받은 답과 그 물음은 뺀다.
  List<AiChatMessage> _answeredSoFar() => [
        for (final (i, m) in _messages.indexed)
          if (!m.failed && !(m.isUser && i > 0 && _messages[i - 1].failed)) m,
      ];

  Future<void> sendMessage(String text) async {
    // 답을 기다리는 동안 또 보내면 앞 물음을 모르는 답이 뒤섞여 온다.
    if (text.trim().isEmpty || _isTyping) return;

    // 현재까지의 대화 (새 사용자 메시지 추가 전)
    final history = _answeredSoFar();
    final conversation = _conversation;

    // 사용자 메시지 추가
    _messages.insert(
        0, AiChatMessage(text: text, isUser: true, chatbotMode: _chatbotMode));
    _isTyping = true;
    notifyListeners();

    try {
      AppLogger.d(
          '[Chatbot][Provider] Calling sendMessageUseCase text=$text chatbotMode=$_chatbotMode');
      // AI 응답 호출 (대화 히스토리, 모델 정보, 챗봇 모드 포함)
      final aiResponse = await _sendMessageUseCase.call(
          text, history, _selectedModel, _chatbotMode);
      // 남은 횟수는 서버가 이미 셌으니 대화를 바꿨어도 반영한다.
      // 답에 횟수가 실려 오면 그것도 실제 값이다.
      if (aiResponse.remainingToday != null) _usageKnown = true;
      _remainingChatsToday = aiResponse.remainingToday ?? _remainingChatsToday;
      _dailyChatLimit = aiResponse.dailyLimit ?? _dailyChatLimit;
      if (conversation != _conversation) {
        notifyListeners();
        return; // 그 사이 새 대화를 시작했다. 답은 버린다.
      }

      // AI 응답의 actionType이 change_mode인 경우, 클라이언트의 챗봇 모드 전환 처리
      if (aiResponse.actionType == chatActionChangeMode &&
          aiResponse.actionData != null) {
        final targetMode = aiResponse.actionData!['targetMode'] as String?;
        // 영상 만들기를 숨긴 동안에는 갈 곳이 없는 모드다.
        if (targetMode != null &&
            (targetMode != chatBotVideoMode || videoEnabled)) {
          _chatbotMode = targetMode;
          AppLogger.d(
              '[Chatbot][Provider] Mode changed dynamically targetMode=$_chatbotMode');
        }
      }

      AppLogger.d(
          '[Chatbot][Provider] AI Response actionType=${aiResponse.actionType} actionData=${aiResponse.actionData}');

      // 고를 것이 음성 하나뿐이면 고르는 창을 띄우지 않는다.
      if (aiResponse.actionType == chatActionAskRouting && videoEnabled) {
        _hasPendingRouting = true;
        AppLogger.d(
            '[Chatbot][Provider] Routing action pending flag set to true');
      } else if (aiResponse.actionType == chatActionVideoPromptRecommendation &&
          aiResponse.actionData != null &&
          videoEnabled) {
        _pendingVideoRecommendations =
            _extractVideoRecommendations(aiResponse.actionData!);
        AppLogger.d(
            '[Chatbot][Provider] Video recommendations pending: $_pendingVideoRecommendations');
      }

      AppLogger.d(
          '[Chatbot][Provider] Send message success replyLength=${aiResponse.text.length} actionType=${aiResponse.actionType}');
      _messages.insert(
          0, aiResponse.copyWith(chatbotMode: _chatbotMode, question: text));
    } catch (e) {
      if (conversation != _conversation) return;
      AppLogger.e('[Chatbot][Provider] 메시지 전송 실패', error: e);
      final reason =
          e is FirebaseFunctionsException ? koreanReason(e.message) : null;
      if (e is FirebaseFunctionsException && e.code == 'resource-exhausted') {
        _usageKnown = true;
        _remainingChatsToday = 0;
      }
      _messages.insert(
        0,
        AiChatMessage(
          text: reason ??
              (looksOffline(e) ? offlineMessage : chatBotAnswerFailedMessage),
          isUser: false,
          chatbotMode: _chatbotMode,
          // 다 써서 못 받은 것도 못 받은 답이다. 전에는 답으로 쳐서, 다음 날
          // 이어 물으면 '모두 사용했어요'가 도우미가 한 말로 서버에 갔다.
          failed: true,
        ),
      );
    } finally {
      if (conversation == _conversation) {
        _isTyping = false;
        notifyListeners();
      }
    }
  }

  List<Map<String, String>> _extractVideoRecommendations(
    Map<String, dynamic> actionData,
  ) {
    final recommendations = <Map<String, String>>[];

    final rawRecommendations = actionData['recommendations'];
    if (rawRecommendations is List) {
      for (final item in rawRecommendations) {
        if (item is Map) {
          final script = item['script']?.toString().trim() ?? '';
          final prompt = item['prompt']?.toString().trim() ?? '';
          if (script.isNotEmpty || prompt.isNotEmpty) {
            recommendations.add({
              'script': script,
              'prompt': prompt,
            });
          }
        }
      }
    }

    if (recommendations.isNotEmpty) {
      return recommendations;
    }

    final rawScripts = actionData['scripts'];
    final rawPrompts = actionData['prompts'];
    if (rawScripts is List) {
      final promptSource =
          rawPrompts is List && rawPrompts.isNotEmpty ? rawPrompts : rawScripts;
      final count = rawScripts.length < promptSource.length
          ? rawScripts.length
          : promptSource.length;
      for (var i = 0; i < count; i++) {
        final script = rawScripts[i].toString().trim();
        final prompt = promptSource[i].toString().trim();
        if (script.isNotEmpty || prompt.isNotEmpty) {
          recommendations.add({
            'script': script,
            'prompt': prompt,
          });
        }
      }
    }

    return recommendations;
  }
}
