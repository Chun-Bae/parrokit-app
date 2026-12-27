// 만들기 도우미(챗봇)가 제 할 일을 밝히는 말(5차 502).
//
// 세 자리가 같은 것을 저마다 적어 서로 어긋났다. 음성 만들기 화면에서 챗봇을
// 열면 모드는 'general'인데,
//   - 머리줄 부제는 모드를 보고 '무엇이든 물어보세요'
//   - 첫 인사는 kVideoStudioEnabled를 보고 '음성 만들기를 도와줄 챗봇이에요'
//   - 입력 칸 힌트도 같은 깃발을 보고 '음성으로 만들 내용을 적어 보세요...'
// 라고 했다. 한 화면이 '무엇이든 물어보라'면서 적는 칸에는 음성 이야기만
// 적으라고 한 셈이다. 모드를 '음성 전문가'로 바꿔도 힌트는 그대로여서,
// 두 모드가 같은 힌트를 썼다.
//
// 이제 셋 다 **지금 모드**만 보고, 그 말을 여기 한 곳에 둔다.

/// 챗봇 모드. 서버(`chatbotFlow`)가 쓰는 값과 같아야 한다.
const String chatBotGeneralMode = 'general';
const String chatBotTtsMode = 'tts';
const String chatBotVideoMode = 'video';

/// 머리줄 이름 아래 한 줄. 아무 모드도 아닐 때는 비운다.
///
/// 전에는 '무엇이든 물어보세요'가 이 줄, 첫 인사, 적는 칸에 세 번 적혀 있었다
/// (군더더기 덜기, 12-28). 이제 적는 칸만 그 말을 한다.
String chatBotSubtitle(String mode) => switch (mode) {
      chatBotTtsMode => '음성 만들기를 도와줄게요',
      chatBotVideoMode => '영상 만들기를 도와줄게요',
      _ => '',
    };

/// 대화를 열거나 새로 시작할 때의 첫 인사.
String chatBotGreeting(String mode) => switch (mode) {
      chatBotTtsMode => '안녕하세요! 음성 만들기를 도와줄게요.\n어떤 음성을 만들고 싶으신가요?',
      chatBotVideoMode => '안녕하세요! 영상 만들기를 도와줄게요.\n어떤 영상을 만들고 싶으신가요?',
      _ => '안녕하세요! 만들기를 도와줄 챗봇이에요.',
    };

/// 아직 아무것도 안 물었을 때 눌러서 물을 수 있는 말. 전에는 '무엇이든
/// 물어보세요'만 세 번 적혀 있어 무엇을 물을 수 있는지 알 수 없었다(12-26).
List<String> chatBotStarters(String language) => [
      '카페에서 쓰는 $language 대화 써 줘',
      '여행에서 쓰는 $language 문장 써 줘',
      '자동 자막은 얼마예요?',
    ];

/// 오늘 물을 수 있는 횟수를 다 썼을 때 시트 맨 위에 적는 말.
String chatBotUsedUpText(int limit) => '오늘 $limit번을 다 썼어요. 내일 다시 쓸 수 있어요.';

/// 답을 못 받은 말풍선 아래 단추.
const String chatBotRetryLabel = '다시 보내기';

/// 받은 글을 음성 만들기로 옮기는 단추.
const String chatBotUseScriptLabel = '음성 만들기에 넣기';

/// 적는 칸에 흐리게 적어 두는 말.
String chatBotInputHint(String mode) => switch (mode) {
      chatBotTtsMode => '음성으로 만들 내용을 적어 보세요...',
      chatBotVideoMode => '영상으로 만들 내용을 적어 보세요...',
      _ => '무엇이든 물어보세요...',
    };
