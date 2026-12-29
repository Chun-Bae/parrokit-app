/// 얼마나 남았는지. 지금까지 [progress](0~1)만큼 하는 데 [spent]이 들었다.
/// 아직 알 수 없으면 null. 자막 넣은 영상 만들기와 백업·불러오기가 쓴다.
///
/// 전에는 자막 영상을 만들 때 영상 길이의 절반이라고 어림해 '3분쯤 걸려요'라고
/// 했다. 기기마다 빠르기가 달라, 몇십 초면 끝나는 영상에도 그랬다(12-29).
String? timeLeftText(Duration spent, double progress) {
  // 처음에는 파일을 여느라 빠르기가 들쭉날쭉하다.
  if (progress < 0.05 || progress >= 1 || spent.inSeconds < 2) return null;
  final seconds = spent.inMilliseconds * (1 - progress) / progress / 1000;
  if (seconds > 55) return '${(seconds / 60).ceil()}분쯤 남았어요';
  // 1초씩 오르내리면 어지럽다.
  return '${(seconds / 5).ceil() * 5}초쯤 남았어요';
}
