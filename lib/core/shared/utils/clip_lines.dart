// 잠금 화면·알림·이어폰의 '이전/다음'이 갈 자막 줄을 고른다(손님 눈 목록 27 '조2', 12-26).
//
// 전에는 알림에 이전/다음 단추가 있는데 눌러도 아무 일이 없었다. 소리만 이어 틀 때
// 자막 줄이 어디인지를 넘기지 않아서다. 화면의 '이전 구간'·'다음 구간'과 같은 줄로
// 가게 한다.

/// 자막 한 줄의 자리. 영상 파일 안의 시각이다.
typedef ClipLine = ({Duration start, Duration end});

/// [position]에서 듣고 있는 줄. 첫 줄이 시작하기 전이면 -1.
///
/// 줄 처음으로 옮긴 직후에는 자리가 몇 밀리초 앞으로 읽히기도 해 조금 봐준다.
int lineIndexAt(List<ClipLine> lines, Duration position) {
  final at = position + const Duration(milliseconds: 60);
  var index = -1;
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].start <= at) index = i;
  }
  return index;
}

/// [step](-1 이전, 1 다음)만큼 옮길 줄. 줄이 없으면 null.
///
/// 첫 줄에서 이전, 마지막 줄에서 다음은 그 줄 처음으로 간다(화면의 단추와 같다).
int? skipTargetLine(List<ClipLine> lines, Duration position, int step) {
  if (lines.isEmpty) return null;
  return (lineIndexAt(lines, position) + step).clamp(0, lines.length - 1);
}
