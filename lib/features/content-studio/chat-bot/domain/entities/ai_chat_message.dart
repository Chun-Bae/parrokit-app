/// 채팅 응답의 `actionType` 값(정리 잡 반복 175).
///
/// 서버가 정한다(`functions/src/contentStudioAi.ts`의 `ChatbotOutputSchema`).
/// 앱은 이 값으로 **추천 문장을 꺼내고, 모드를 바꾸고, 말풍선 아래 단추를
/// 고른다.** 전에는 세 파일 스물두 자리가 글자를 손으로 적었다 - 하나만 틀려도
/// 그 단추가 조용히 안 뜬다.
const String chatActionNone = 'none';
const String chatActionAskRouting = 'ask_routing';
const String chatActionChangeMode = 'change_mode';
const String chatActionTtsTrigger = 'tts_trigger';
const String chatActionVideoTrigger = 'video_trigger';
const String chatActionScriptRecommendation = 'script_recommendation';
const String chatActionVideoPromptRecommendation =
    'video_prompt_recommendation';

/// 서버 스키마의 값 모두. 서버와 같아야 한다(`chat_action_type_test`).
const List<String> chatActionTypes = [
  chatActionNone,
  chatActionAskRouting,
  chatActionChangeMode,
  chatActionTtsTrigger,
  chatActionVideoTrigger,
  chatActionScriptRecommendation,
  chatActionVideoPromptRecommendation,
];

class AiChatMessage {
  final String text;
  final bool isUser;
  final String? recommendedPrompt;

  /// [chatActionTypes] 중 하나(서버가 정한다).
  final String? actionType;
  final Map<String, dynamic>? actionData;
  final String? chatbotMode; // 메시지 생성 당시의 에이전트 모드

  /// 이 응답 시점 기준 오늘 남은/전체 채팅 횟수. AI 응답에만 채워짐.
  final int? remainingToday;
  final int? dailyLimit;

  /// 답을 못 받아 대신 적은 말인지. 다시 보낼 수 있고, 서버에 지난 대화로
  /// 보내지 않는다.
  final bool failed;

  /// AI가 답한 말이면 무엇을 물었는지. 인사말이나 앱이 적은 안내에는 없다.
  /// 이 답을 신고할 때 함께 보낸다.
  final String? question;

  const AiChatMessage({
    required this.text,
    required this.isUser,
    this.recommendedPrompt,
    this.actionType,
    this.actionData,
    this.chatbotMode,
    this.remainingToday,
    this.dailyLimit,
    this.failed = false,
    this.question,
  });

  AiChatMessage copyWith({
    String? text,
    bool? isUser,
    String? recommendedPrompt,
    String? actionType,
    Map<String, dynamic>? actionData,
    String? chatbotMode,
    int? remainingToday,
    int? dailyLimit,
    String? question,
  }) {
    return AiChatMessage(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      recommendedPrompt: recommendedPrompt ?? this.recommendedPrompt,
      actionType: actionType ?? this.actionType,
      actionData: actionData ?? this.actionData,
      chatbotMode: chatbotMode ?? this.chatbotMode,
      remainingToday: remainingToday ?? this.remainingToday,
      dailyLimit: dailyLimit ?? this.dailyLimit,
      failed: failed,
      question: question ?? this.question,
    );
  }

  /// 화면에 보인 답 전부(말풍선 글과 추천 글).
  String get answer =>
      [text, ...scripts.where((s) => !text.contains(s))].join('\n');

  /// 답에 실려 온 읽을 글. 없으면 빈 목록.
  List<String> get scripts {
    if (actionType != chatActionScriptRecommendation) return const [];
    final many = actionData?['scripts'];
    final one = actionData?['text'];
    return [
      if (many is List)
        ...many.map((e) => e.toString().trim())
      else if (one != null)
        one.toString().trim(),
    ].where((e) => e.isNotEmpty).toList();
  }
}
