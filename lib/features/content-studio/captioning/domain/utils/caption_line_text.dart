/// 자막 한 줄을 둘로 나누거나 두 줄을 하나로 합칠 때 글을 어떻게 옮길지.
library;

/// [text]를 앞에서 [ratio](0~1)쯤 되는 자리에서 둘로 나눈다.
///
/// 문장이 끝난 자리, 쉼표, 띄어쓴 자리 차례로 고른다. 낱말 가운데는 자르지
/// 않는다. 나눌 자리가 없으면 모두 앞줄에 둔다. 빠지는 글자는 없다.
(String, String) splitLineText(String text, double ratio) {
  final line = text.trim();
  int? best;
  var bestCost = double.infinity;
  for (var i = 1; i < line.length; i++) {
    final before = line[i - 1];
    final spaced = line[i].trim().isEmpty;
    final double bonus;
    if (_sentenceEnd.hasMatch(before) &&
        (spaced || _wideMark.hasMatch(before)) &&
        !_closing.hasMatch(line[i])) {
      bonus = 0.25;
    } else if (_comma.hasMatch(before) &&
        (spaced || _wideMark.hasMatch(before))) {
      bonus = 0.1;
    } else if (spaced) {
      bonus = 0;
    } else {
      continue;
    }
    final cost = (i / line.length - ratio).abs() - bonus;
    if (cost < bestCost) {
      bestCost = cost;
      best = i;
    }
  }
  if (best == null) return (line, '');
  return (line.substring(0, best).trim(), line.substring(best).trim());
}

/// 두 줄의 글을 잇는다. 일본어·중국어끼리는 띄우지 않는다.
String joinLineText(String first, String second) {
  final a = first.trim(), b = second.trim();
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  final wide = _noSpace.hasMatch(a[a.length - 1]) && _noSpace.hasMatch(b[0]);
  return wide ? '$a$b' : '$a $b';
}

final _sentenceEnd = RegExp(r'''[.!?…。！？"”』」)]''');
final _comma = RegExp('[,;:、，；：]');

/// 뒤를 띄지 않는 부호(일본어·중국어).
final _wideMark = RegExp('[。！？、，；：」』]');

/// 문장 끝 부호 뒤에 이어 붙는 닫는 부호. 이 앞에서는 나누지 않는다.
final _closing = RegExp(r'''[.!?…。！？"”』」)]''');

final _noSpace = RegExp('[\u3000-\u30ff\u3400-\u9fff\uff00-\uffef]');
