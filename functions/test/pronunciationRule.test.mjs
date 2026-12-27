// 자동 채우기의 발음(손님 눈 목록 48 '그3', 12-27). firebase-admin 없이 돈다.
import {test} from "node:test";
import assert from "node:assert/strict";
import {fitPronunciation, pronunciationRule} from "../lib/pronunciationRule.js";

test("중국어만 병음을 달라고 한다", () => {
  assert.match(pronunciationRule("중국어", "huge → 휴지"), /병음/);
  for (const language of ["영어", "일본어"]) {
    const rule = pronunciationRule(language, "huge → 휴지");
    assert.doesNotMatch(rule, /병음/);
    assert.match(rule, /huge → 휴지/);
  }
});

test("한도를 넘으면 병음만 남긴다", () => {
  const short = {pronunciation: "nǐ hǎo (니 하오)", translation: "안녕"};
  assert.deepEqual(fitPronunciation(short), short);
  const pinyin = "nǐ hǎo ".repeat(20).trim();
  assert.deepEqual(
    fitPronunciation({...short, pronunciation: `${pinyin} (${"니 하오 ".repeat(20)})`}),
    {...short, pronunciation: pinyin}
  );
  const hangul = {pronunciation: "가".repeat(230)};
  assert.deepEqual(fitPronunciation(hangul), hangul);
});
