// 챗봇이 앱에 대해 말할 사실과 프롬프트(2026-12-26).
//
// 전에는 프롬프트에 앱 이야기가 없어 값을 물으면 지어내게 돼 있었고, 모델은
// us-central1에 없는 것을 부르고 있어 답이 한 번도 오지 않았다.
//
// 실행: npm run build && node --test test/chatbotFacts.test.mjs
import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {genkit} from "genkit";
import {chatbotDay, chatbotFacts} from "../lib/chatbotFacts.js";

test("값은 pricing.ts와 같다", () => {
  const facts = chatbotFacts();
  assert.match(facts, /1분에 6 패롯\(10초에 1\)/);
  assert.match(facts, /Google 목소리는 100자에 1 패롯/);
  assert.match(facts, /ElevenLabs는 20자에 1 패롯\(Flash 모델은 40자/);
  assert.match(facts, /Gemini는 60자에 1 패롯\(Lite 모델은 120자\)/);
  assert.match(facts, /하루 30번까지/);
});

test("하루는 한국 자정에 바뀐다", () => {
  assert.equal(chatbotDay(Date.parse("2026-12-26T14:59:59Z")), "2026-12-26");
  assert.equal(chatbotDay(Date.parse("2026-12-26T15:00:00Z")), "2026-12-27");
});

test("프롬프트에 사실·지난 대화·물은 말이 실린다", async () => {
  const ai = genkit({promptDir: "./prompts"});
  for (const name of ["general-agent", "tts-specialist-agent"]) {
    const rendered = await ai.prompt(`chatbots/${name}`).render({
      message: "자동 자막은 얼마예요?",
      facts: chatbotFacts(),
      history: [
        {role: "user", text: "안녕"},
        {role: "model", text: "무엇을 만들까요?"},
      ],
    });
    const all = JSON.stringify(rendered.messages);
    assert.ok(all.includes("1분에 6 패롯"), `${name}: 사실`);
    assert.ok(all.includes("'새 클립'"), `${name}: 따옴표가 그대로`);
    assert.ok(all.includes("무엇을 만들까요?"), `${name}: 지난 대화`);
    const last = rendered.messages.at(-1);
    assert.equal(last.role, "user");
    assert.ok(JSON.stringify(last).includes("자동 자막은 얼마예요?"));
  }
});

test("문장의 뜻을 묻는 말에 어떻게 답할지 적혀 있다", async () => {
  // 문장 상세의 '물어보기'가 여기로 온다. 만들기만 돕는다고 적혀 있으면 뜻을
  // 물어도 음성 이야기로 답한다.
  const ai = genkit({promptDir: "./prompts"});
  const rendered = await ai.prompt("chatbots/general-agent").render({
    message: "Break a leg!\n행운을 빌어!\n\n왜 이런 뜻이에요?",
    facts: chatbotFacts(),
    history: [],
  });
  const all = JSON.stringify(rendered.messages);
  assert.ok(all.includes("배우는 문장의 뜻과 쓰임을 알려 준다"));
  assert.ok(all.includes("문장이나 단어의 뜻, 문법, 쓰임, 비슷한 표현을 물으면"));
  assert.ok(JSON.stringify(rendered.messages.at(-1)).includes("행운을 빌어!"));
});

test("모델을 부르는 두 곳이 같은 지역(global)을 쓴다", () => {
  for (const file of ["contentStudioAi", "sentenceAssist"]) {
    const code = readFileSync(`src/${file}.ts`, "utf8");
    const regions = [...code.matchAll(/vertexAI\(\{location: "([^"]+)"/g)];
    assert.deepEqual(regions.map((m) => m[1]), ["global"], file);
  }
});

test("실패 원문을 앱에 내보내지 않는다", () => {
  const code = readFileSync("src/contentStudioAi.ts", "utf8");
  const from = code.indexOf("export const generateChatbotResponse");
  const to = code.indexOf("export const getChatbotUsage");
  assert.ok(from > 0 && to > from);
  assert.ok(!code.slice(from, to).includes("error.message"));
});
