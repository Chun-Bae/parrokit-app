// 로그인·가입·비밀번호 찾기의 결과 안내(5차 416).
//
// 로그인 화면에만 '~습니다' 열네 곳이 남아 있었다. 게다가 소셜 로그인
// 네 가지가 성공·실패 글을 각자 적어, 같은 문장이 여덟 번 되풀이됐다.
// 앱의 다른 곳은 모두 '~어요'로 말한다.

/// 로그인했을 때. [how]는 '구글'·'카카오' 같은 방법 이름(이메일이면 비운다).
String signedInMessage([String how = '']) =>
    how.isEmpty ? '로그인했어요.' : '$how로 로그인했어요.';

/// 소셜 단추로 계정이 새로 생겼을 때. 쓰던 사람이 다른 단추를 눌렀으면 이
/// 말로 알아챈다.
String signedUpMessage(String how) => '$how로 새로 가입했어요.';

/// 로그인 화면에서, 이 폰에서 로그아웃한 사람이 들어왔던 길.
String lastSignInWayText(String way) => '마지막으로 $way로 로그인했어요.';

/// 로그인을 마치지 못했을 때.
String signInFailedMessage([String how = '']) => how.isEmpty
    ? '로그인하지 못했어요. 잠시 뒤 다시 해 주세요.'
    : '$how 로그인을 마치지 못했어요. 잠시 뒤 다시 해 주세요.';

/// 가입을 마치지 못했을 때.
const String signUpFailedMessage = '가입하지 못했어요. 잠시 뒤 다시 해 주세요.';

/// 가입하려는 이메일로 이미 계정이 있을 때.
const String emailTakenMessage = '이미 가입한 이메일이에요. 로그인하거나 비밀번호를 재설정해 주세요.';

/// 이메일이나 비밀번호가 틀렸을 때. 서버가 어느 쪽인지 알려 주지 않는다.
const String wrongAccountMessage = '이메일 또는 비밀번호가 올바르지 않아요.';

/// 비밀번호를 만든 적이 없는 사람에게.
const String otherWayHint = '구글·카카오 등으로 가입했으면 아래 단추로 로그인해 주세요.';

/// 비밀번호 찾기 메일을 보냈을 때.
const String resetMailSentMessage = '비밀번호를 다시 정하는 메일을 보냈어요.';

/// 한 번 더 보냈을 때.
const String resetMailSentAgainMessage = '메일을 다시 보냈어요.';

/// 보낸 뒤 화면에 남는 안내. 가입하지 않은 이메일이어도 서버는 '보냈다'고만
/// 답하므로(계정이 있는지 숨기는 설정, 12-26 확인) 안 올 수 있다고 적는다.
const String resetMailMissingHint =
    '안 보이면 스팸함도 봐 주세요. 가입하지 않은 이메일이거나 구글·카카오 등으로 가입했으면 메일이 안 올 수 있어요.';

/// 그 메일을 보내지 못했을 때.
const String resetMailFailedMessage = '메일을 보내지 못했어요. 잠시 뒤 다시 해 주세요.';

/// 그 이메일로 가입한 사람이 없을 때. 로그인과 비밀번호 찾기가 같은 말을
/// 쓴다(5차 437).
const String emailNotFoundMessage = '등록되지 않은 이메일이에요.';
