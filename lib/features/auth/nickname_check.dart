import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';

/// 닉네임 중복 확인의 결과. 화면은 이 셋을 그대로 상태에 옮긴다.
class NicknameCheckResult {
  const NicknameCheckResult({
    required this.available,
    required this.checked,
    required this.message,
  });

  /// 이 이름을 쓸 수 있나.
  final bool available;

  /// 확인을 **끝낸** 것으로 볼 수 있나.
  ///
  /// 실패했을 때만 false다. 실패를 '확인함'으로 두면 다음 단추가 열려,
  /// 확인하지 못한 이름으로 넘어간다.
  final bool checked;

  /// 화면에 적을 안내.
  final String message;
}

/// 닉네임이 쓸 수 있는 이름인지 묻는다(정리 잡 반복 104).
///
/// 전에는 이 세 갈래가 **온보딩과 회원가입 두 화면에 37줄 똑같이** 적혀
/// 있었다. 빈 이름·중복·실패를 어떻게 다룰지가 두 벌이면, 한 곳만 다듬었을 때
/// **같은 이름을 두 화면에서 다르게 판단한다.**
///
/// [isAvailable]은 `UserProvider.isNicknameAvailable`을 넘기면 된다. 테스트가
/// 서버 없이 세 갈래를 다 돌려 보려고 끼워 넣을 수 있게 열어 뒀다.
///
/// 상태를 직접 건드리지 않는다 — 화면이 `setState`로 옮긴다. 그래서 `mounted`
/// 검사는 부르는 쪽 몫이다.
Future<NicknameCheckResult> checkNicknameAvailability({
  required String nickname,
  required Future<bool> Function(String nickname) isAvailable,
}) async {
  // 앞뒤 빈칸은 여기서 뗀다(정리 잡 반복 878). 전에는 온보딩·회원가입이 저마다
  // 떼고 넘겼다. 한 화면이 빠뜨리면 ' 앵무 '를 묻고 '앵무'를 저장해, 남이 쓰는
  // 이름을 쓸 수 있다고 볼 수 있었다.
  nickname = nickname.trim();
  final problem = nicknameProblem(nickname);
  if (problem != null) {
    // 빈 이름이나 쓸 수 없는 글자가 든 이름은 서버에 묻지 않는다. '/'가 든
    // 이름을 물으면 늘 실패해 '잠시 뒤 다시 시도해 주세요.'만 되풀이했다
    // (손님 눈 목록 31 '느2').
    return NicknameCheckResult(
      available: false,
      checked: true,
      message: problem,
    );
  }

  try {
    final ok = await isAvailable(nickname);
    return NicknameCheckResult(
      available: ok,
      checked: true,
      message: ok ? nicknameAvailableMessage : nicknameTakenMessage,
    );
  } catch (e) {
    AppLogger.e('[Auth] 닉네임 중복 확인 실패', error: e);
    return const NicknameCheckResult(
      available: false,
      // 확인하지 못했다. 다음 단추를 열어 주면 안 된다.
      checked: false,
      message: nicknameCheckFailedMessage,
    );
  }
}
