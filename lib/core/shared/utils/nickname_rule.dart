/// 닉네임 규칙. 온보딩과 프로필 수정이 같은 값을 쓴다.
///
/// 전에는 프로필 수정에만 15자 제한이 있고 온보딩에는 없었다. 그래서 처음에
/// 16자가 넘는 닉네임을 만들면 나중에 프로필 수정 화면에서는 그 길이를 다시
/// 칠 수 없어 고치지도 못했다(5차).
const int nicknameMaxLength = 15;

/// 닉네임 검사 안내. 온보딩·회원가입·프로필 수정이 같은 말을 쓴다(5차 317).
///
/// 전에는 세 화면에 같은 글이 따로 적혀 있어서, 한 곳의 말을 다듬으면
/// 나머지는 예전 말로 남았다. '입력해주세요'도 앱의 다른 곳('~해 주세요')과
/// 달랐다.
const String nicknameNeededMessage = '닉네임을 적어 주세요.';
const String nicknameAvailableMessage = '쓸 수 있는 이름이에요.';
const String nicknameTakenMessage = '이미 누가 쓰고 있어요.';

/// 중복 확인을 하지 않고 저장·다음으로 가려 할 때(5차 409).
///
/// 네 화면이 세 가지 말을 쓰고 있었다. 프로필 편집은 토스트로
/// '닉네임 중복 확인을 먼저 완료해 주세요.'라 하면서, 꺼진 단추의 까닭은
/// "'중복 확인'을 먼저 눌러 주세요."라고 해 같은 화면 안에서도 달랐다.
/// 무엇을 누르면 되는지 말하는 쪽으로 맞춘다.
const String nicknameCheckNeededMessage = "'중복 확인'을 먼저 눌러 주세요.";

/// 중복 확인이 서버 쪽 사정으로 막혔을 때(5차 437).
/// 온보딩과 회원가입이 같은 말을 쓴다.
const String nicknameCheckFailedMessage = '닉네임을 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요.';

/// 이름을 정하지 못했을 때. 전에는 '잘 되지 않았어요'라 무엇이 안 됐는지
/// 알 수 없었다(5차 437).
const String nicknameSaveFailedMessage = '이름을 정하지 못했어요. 다시 시도해 주세요.';

/// 이름에 쓸 수 없는 글자가 있을 때(손님 눈 목록 31 '느2').
const String nicknameSlashMessage = "이름에 '/'는 쓸 수 없어요.";
const String nicknameNotAllowedMessage = '이 이름은 쓸 수 없어요. 다른 이름을 적어 주세요.';

/// 눈에 보이지 않는 글자. 빈칸도 여기에 든다.
///
/// 한글 채움 문자(U+3164)만 적은 '투명 닉네임'은 `trim()`이 걸러 내지 못한다.
final RegExp _invisibleLetters =
    RegExp(r'[\s\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180E\u200B-\u200F'
        r'\u202A-\u202E\u2060-\u206F\u2800\u3164\uFE00-\uFE0F\uFEFF\uFFA0]');

/// 화면에 아무것도 안 보이는 이름인가. 이름이 없어도 그렇게 본다.
bool isBlankName(String? name) =>
    name == null || name.replaceAll(_invisibleLetters, '').isEmpty;

/// 이름을 화면에 보여 줄 글로 바꾼다. 보이는 글자가 없으면 [fallback]을 쓴다.
String shownName(String? name, String fallback) =>
    isBlankName(name) ? fallback : name!;

/// 이 이름을 `nicknames/{이름}` 문서로 둘 수 있나.
///
/// 닉네임은 문서 이름으로도 쓰인다. '/'가 들면 문서가 아니라 길이 되고, '.'·
/// '..'·'__이름__'은 Firestore가 쓰는 이름이라 받아 주지 않는다. 구글·카카오가
/// 준 이름('김민수/영업팀')에는 이런 글자가 있을 수 있다.
bool canReserveNickname(String? nickname) =>
    nickname != null &&
    nickname.isNotEmpty &&
    !nickname.contains('/') &&
    nickname != '.' &&
    nickname != '..' &&
    !RegExp(r'^__.*__$').hasMatch(nickname);

/// 서버에 묻기 전에 막을 이름이면 그 까닭을, 괜찮으면 null을 준다.
String? nicknameProblem(String nickname) {
  if (isBlankName(nickname)) return nicknameNeededMessage;
  if (nickname.contains('/')) return nicknameSlashMessage;
  if (!canReserveNickname(nickname)) return nicknameNotAllowedMessage;
  return null;
}
