// 옛 앱에는 창을 여는 답을 보내지 않는다(2026-12-26).
//
// 2.0까지의 앱은 도우미 창 위에 창을 하나 더 열면 화면이 굳는다. 대본을
// 추천받으면 그 창이 저절로 열린다.
//
// 실행: npm run build && node --test test/chatbotOldApp.test.mjs
import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {answerWithoutSheet} from "../lib/chatbotOldApp.js";

test("추천 대본은 말풍선에 이어 적는다", () => {
  assert.deepEqual(
    answerWithoutSheet({
      reply: "이런 대본은 어때요?",
      actionType: "script_recommendation",
      actionData: {scripts: ["Can I get a latte?", " ", "For here, please."]},
    }),
    {
      reply: "이런 대본은 어때요?\n\nCan I get a latte?\n\nFor here, please.",
      actionType: "none",
    }
  );
});

test("대본이 text로 오거나 이미 말에 들었어도 한 번만 적는다", () => {
  assert.equal(
    answerWithoutSheet({
      reply: "써 봤어요.",
      actionType: "script_recommendation",
      actionData: {text: "See you."},
    }).reply,
    "써 봤어요.\n\nSee you."
  );
  assert.equal(
    answerWithoutSheet({
      reply: "See you.",
      actionType: "script_recommendation",
      actionData: {scripts: ["See you."]},
    }).reply,
    "See you."
  );
  assert.deepEqual(
    answerWithoutSheet({reply: "네", actionType: "script_recommendation"}),
    {reply: "네", actionType: "none"}
  );
});

test("모드를 고르는 창과 영상 추천 창도 열지 않는다", () => {
  for (const actionType of ["ask_routing", "video_prompt_recommendation"]) {
    assert.deepEqual(
      answerWithoutSheet({
        reply: "무엇을 도와 드릴까요?",
        actionType,
        actionData: {text: "x", routingOptions: ["tts"]},
      }),
      {reply: "무엇을 도와 드릴까요?", actionType: "none"}
    );
  }
});

test("창을 열지 않는 답은 그대로 둔다", () => {
  for (const actionType of ["none", "change_mode", "tts_trigger"]) {
    const answer = {reply: "네", actionType, actionData: {text: "Hi"}};
    assert.equal(answerWithoutSheet(answer), answer);
  }
});

test("opensSheets를 보낸 앱만 원래 답을 받는다", () => {
  const code = readFileSync(
    new URL("../lib/contentStudioAi.js", import.meta.url), "utf8");
  assert.match(code, /opensSheets === true \?\s*answer :\s*\(0, \w+\.answerWithoutSheet\)\(answer\)/);
});
