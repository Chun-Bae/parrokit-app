/** 챗봇이 돌려주는 답에서 여기서 보는 것만. */
interface ChatbotAnswer {
  reply: string;
  actionType: string;
  actionData?: {
    text?: string | null;
    scripts?: string[] | null;
    [key: string]: unknown;
  } | null;
}

/** 옛 앱이 받으면 도우미 창 위에 창을 하나 더 여는 답. */
const SHEET_ACTIONS = new Set([
  "ask_routing",
  "script_recommendation",
  "video_prompt_recommendation",
]);

/**
 * 창을 여는 답을 말풍선에 다 적은 답으로 바꾼다.
 *
 * 2.0까지의 앱은 도우미 창 위에 창을 하나 더 열면 화면이 굳어 앱을 끄는 수밖에
 * 없다(2026-12-26). 대본을 추천받으면 그 창이 저절로 열린다. 고친 앱은
 * opensSheets: true를 보내고 원래 답을 그대로 받는다. 옛 앱이 사라지면 지운다.
 *
 * @param {T} answer 챗봇의 답
 * @return {T | ChatbotAnswer} 창을 열지 않는 답
 */
export function answerWithoutSheet<T extends ChatbotAnswer>(
  answer: T
): T | ChatbotAnswer {
  if (!SHEET_ACTIONS.has(answer.actionType)) return answer;
  const data = answer.actionData;
  const scripts = data?.scripts?.length ?
    data.scripts :
    [data?.text ?? ""];
  const missing = answer.actionType === "script_recommendation" ?
    scripts.filter((s) => s.trim() && !answer.reply.includes(s.trim())) :
    [];
  return {
    reply: [answer.reply, ...missing].filter((s) => s.trim()).join("\n\n"),
    actionType: "none",
  };
}
