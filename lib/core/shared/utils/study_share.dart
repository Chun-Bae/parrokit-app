import 'package:flutter/widgets.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:share_plus/share_plus.dart';

/// 공유 창이 뜰 자리. 아이패드는 이것이 없거나 화면 밖으로 나가면 창을 띄우지 않고
/// 실패한다(share_plus).
///
/// 전에는 문장 파일, 문장·단어 파일, 자막 영상을 보낼 때 안 넘겨서 아이패드에서는
/// 늘 '내보내지 못했어요'였다(12-29).
Rect shareOriginOf(BuildContext context) {
  final screen = Offset.zero & MediaQuery.sizeOf(context);
  final box = context.findRenderObject();
  final shown = box is RenderBox && box.hasSize
      ? (box.localToGlobal(Offset.zero) & box.size).intersect(screen)
      : Rect.zero;
  // 화면만 한 것 옆에는 창을 놓을 데가 없다. 한가운데를 가리킨다.
  if (shown.isEmpty || shown.height > screen.height / 2) {
    return Rect.fromCenter(center: screen.center, width: 1, height: 1);
  }
  return shown;
}

/// 문장이나 단어를 글로 보내는 휴대폰의 공유 창을 연다.
Future<void> shareStudyText(
  BuildContext context, {
  required String title,
  required String subject,
  required String text,
}) async {
  await SharePlus.instance.share(ShareParams(
    title: title,
    subject: subject,
    text: text,
    sharePositionOrigin: shareOriginOf(context),
  ));
}

/// 문장을 공유할 때 보낼 글. 빈 칸(발음·작성자 없음)은 빼고 잇는다.
///
/// 전에는 빈 발음도 줄을 차지해 뜻 다음에 빈 줄이 하나 더 들어갔다(안드로이드
/// 공유 창 미리 보기에서 봄, 점검 110번, 12-21 — 아이폰도 같은 글).
String sentenceShareText({
  required String text,
  required String translation,
  required String pronunciation,
  required String author,
}) {
  return _shareText([
    text,
    translation,
    pronunciation,
    if (author.trim().isNotEmpty) 'by $author',
  ]);
}

/// 단어를 공유할 때 보낼 글. 예문은 첫 하나만 붙인다.
String wordShareText(MyWord word) {
  final example = word.examples.firstOrNull;
  return _shareText([
    word.word,
    word.meaning,
    word.pronunciation,
    if (example != null) ...['\n${example.text}', example.translation],
  ]);
}

String _shareText(List<String> lines) =>
    '${lines.where((line) => line.trim().isNotEmpty).join('\n')}'
    '\n\nParrokit에서 함께 연습해요.';
