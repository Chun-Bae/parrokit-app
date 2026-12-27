// 목소리를 안 골랐을 때 쓸 구글 목소리(12-26). firebase-admin 없이 돈다.
import {test} from "node:test";
import assert from "node:assert/strict";
import {defaultGoogleVoice} from "../lib/ttsVoice.js";

test("아는 언어는 그 언어의 Standard 목소리다", () => {
  assert.equal(defaultGoogleVoice("en-US"), "en-US-Standard-A");
  assert.equal(defaultGoogleVoice("en"), "en-US-Standard-A");
  assert.equal(defaultGoogleVoice("ko-KR"), "ko-KR-Standard-A");
  assert.equal(defaultGoogleVoice("ja-JP"), "ja-JP-Standard-A");
});

test("모르는 언어에는 영어 목소리를 붙이지 않고 구글에 맡긴다", () => {
  for (const code of ["cmn-CN", "es-ES", "fr-FR", "de-DE", "en-GB"]) {
    assert.equal(defaultGoogleVoice(code), undefined, code);
  }
});
