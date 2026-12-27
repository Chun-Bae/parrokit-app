/**
 * 목소리를 안 골랐을 때 쓸 구글 목소리.
 *
 * Standard를 쓴다(Journey·Neural2는 pitch를 거절한다). 모르는 언어에 영어
 * 목소리를 붙이면 구글이 언어가 다르다며 거절해, 중국어·스페인어·프랑스어·
 * 독일어는 기본 목소리로 한 번도 만들 수 없었다. 이름을 비우면 구글이 그
 * 언어의 목소리를 고른다.
 *
 * @param {string} languageCode 'en-US' 꼴의 언어 코드
 * @return {string | undefined} 목소리 이름, 구글에 맡기면 undefined
 */
export function defaultGoogleVoice(languageCode: string): string | undefined {
  if (languageCode === "en" || languageCode.startsWith("en-US")) {
    return "en-US-Standard-A";
  }
  if (languageCode.startsWith("ko")) return "ko-KR-Standard-A";
  if (languageCode.startsWith("ja")) return "ja-JP-Standard-A";
  return undefined;
}
