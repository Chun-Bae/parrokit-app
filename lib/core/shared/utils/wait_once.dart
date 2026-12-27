final Set<String> _waiting = {};

/// 창을 열기 전에 읽어 오는 일을 한 번에 하나만 한다. [key]로 이미 기다리는 중이면
/// [wait]를 부르지 않고 null을 돌려준다.
///
/// 단추를 두 번 누르면 읽어 오는 동안 둘째 누름도 들어와, 같은 창이 둘 겹쳐 떴다
/// (손님 눈 목록 24 '버2', 12-25). 창이 뜬 뒤의 누름은 `SecondTapGuard`가 막는다.
///
/// [wait] 안에서 창을 띄우지 않는다. 창이 닫히지 않은 채 사라지면 표시가 영영 남아
/// 다시는 못 연다.
Future<T?> waitOnce<T>(String key, Future<T?> Function() wait) async {
  if (!_waiting.add(key)) return null;
  try {
    return await wait();
  } finally {
    _waiting.remove(key);
  }
}
