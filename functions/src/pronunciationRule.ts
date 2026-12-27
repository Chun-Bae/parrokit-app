/** 앱과 Firestore 규칙이 받는 발음 글자 수. */
const MAX_PRONUNCIATION_LENGTH = 200;

/**
 * 발음 칸을 어떻게 적을지 모델에 주는 한 줄. 중국어는 한글만으로는 성조를 알 수
 * 없어(买와 卖가 둘 다 '마이') 병음을 앞에 적는다.
 *
 * @param {string} language 원문 언어
 * @param {string} example 다른 언어에 보일 예 (원문 → 한글 표기)
 * @return {string} 프롬프트 한 줄
 */
export function pronunciationRule(language: string, example: string): string {
  if (language === "중국어") {
    return "- pronunciation: 성조 부호를 붙인 병음을 낱말마다 띄어 소문자로 " +
      "적고, 그 뒤 괄호 안에 소리 나는 대로 적은 한글 표기를 넣은 한 줄 " +
      "(예: 你好 → nǐ hǎo (니 하오)). 부호는 빼라.\n";
  }
  return "- pronunciation: 소리 나는 대로 적은 한글 표기 한 줄 " +
    `(예: ${example}). 부호는 빼라.\n`;
}

/**
 * 긴 중국어 문장은 병음과 한글을 다 적으면 한도를 넘는다. 넘으면 병음만 남긴다.
 *
 * @param {T} output 모델이 만든 것
 * @return {T} 발음을 한도에 맞춘 것
 */
export function fitPronunciation<T extends {pronunciation: string}>(
  output: T
): T {
  const text = output.pronunciation.trim();
  if (text.length <= MAX_PRONUNCIATION_LENGTH) return output;
  const at = text.indexOf(" (");
  return at > 0 && at <= MAX_PRONUNCIATION_LENGTH ?
    {...output, pronunciation: text.slice(0, at)} :
    output;
}
