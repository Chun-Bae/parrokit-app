import {captionCost, ttsCost} from "./pricing";

/** 한 번에 받는 질문 길이. 넘으면 자른다. */
export const CHATBOT_MESSAGE_LIMIT = 2000;

/**
 * 챗봇이 앱에 대해 답할 때 쓰는 사실. 전에는 프롬프트에 앱 이야기가 없어서
 * 값이나 되는 일을 물으면 지어내게 돼 있었고, 숨긴 영상 만들기까지 권했다
 * (2026-12-26).
 *
 * 값은 pricing.ts에서 셈해 적는다. 영상 만들기를 다시 열면(앱의
 * kVideoStudioEnabled) 여기와 general·tts 프롬프트의 영상 줄을 함께 고친다.
 *
 * @return {string} 한 줄에 하나씩 적은 사실
 */
export function chatbotFacts(): string {
  const chars = (provider: string, modelId?: string) => {
    let length = 1;
    while (ttsCost({text: "a".repeat(length + 1), provider, modelId}) <= 1) {
      length++;
    }
    return length;
  };
  return [
    "- 패로킷은 영상과 문장으로 외국어를 따라 말하며 공부하는 앱이다. " +
      "이 챗봇은 '새 클립'과 '음성 만들기' 화면에 있다.",
    "- 새 클립: 폰에 있는 영상이나 소리 파일을 골라 자막을 단다. 손으로 " +
      "적으면 패롯이 들지 않는다. '자동 자막 만들기'는 고른 구간 " +
      `1분에 ${captionCost(60_000)} 패롯(10초에 ${captionCost(10_000)})이다.`,
    "- 음성 만들기: 적은 글을 읽는 음성을 만든다. 한 번에 240자까지다. " +
      `Google 목소리는 ${chars("google")}자에 1 패롯(또렷하고 가장 싸다), ` +
      `ElevenLabs는 ${chars("elevenlabs", "eleven_multilingual_v2")}자에 ` +
      `1 패롯(Flash 모델은 ${chars("elevenlabs", "eleven_flash_v2_5")}자, ` +
      "사람처럼 자연스럽다), " +
      `Gemini는 ${chars("gemini", "gemini-3.8-flash-tts")}자에 1 패롯` +
      `(Lite 모델은 ${chars("gemini", "gemini-3.8-flash-lite-tts")}자)이다. ` +
      "올림해서 받는다.",
    "- 챗봇과 이야기하는 것은 패롯이 들지 않고 하루 30번까지다.",
    "- 패롯은 더보기의 '충전'이나 광고 보기로 얻는다. 구독하면 매달 받는다.",
    "- 글로 새 영상을 만드는 기능은 지금 없다. 권하지 않는다.",
    "- 그 밖에 앱에 대해 모르는 것은 모른다고 하고, " +
      "더보기의 '자주 묻는 질문·문의'를 알려 준다.",
  ].join("\n");
}

/**
 * 챗봇 하루 횟수를 세는 날짜(한국 날짜). 전에는 UTC라 '내일 다시'라고 해 놓고
 * 자정이 아니라 아침 9시에 풀렸다.
 *
 * @param {number} now 지금(밀리초)
 * @return {string} YYYY-MM-DD
 */
export function chatbotDay(now: number = Date.now()): string {
  return new Date(now + 9 * 60 * 60 * 1000).toISOString().slice(0, 10);
}
