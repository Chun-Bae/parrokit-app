import 'package:flutter/material.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/sentence_url_import.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

/// 가져올 곳으로 고른 방법. [url]이 null이면 파일에서, 아니면 그 주소에서 가져온다.
class SentenceImportSource {
  const SentenceImportSource.file() : url = null;
  const SentenceImportSource.url(String this.url);

  final String? url;
}

/// 주소 칸에 적은 글로는 가져올 수 없을 때 그 까닭. 가져올 수 있으면 null.
///
/// 전에는 무엇을 적든 창을 닫고 나서 알림으로만 알렸다. 주소를 비우거나
/// http로 적으면 창이 닫혀, 메뉴를 다시 열고 주소를 처음부터 다시 적어야 했다
/// (손님 눈 목록 8 '누', 12-24 에뮬레이터). 창 안 주소 칸 아래에 바로 알린다.
String? sentenceImportUrlProblem(String input) {
  if (input.trim().isEmpty) return '주소를 적어 주세요.';
  try {
    SentenceUrlImport.downloadUri(input);
    return null;
  } on SentenceUrlException {
    // 주소 칸이 좁아 긴 말은 '…쓸 수 있어'와 '요.'로 꺾였다. 짧게 적는다.
    return 'https 주소만 쓸 수 있어요.';
  }
}

/// CSV·엑셀 가져오기 창. 위(헤드)에는 제목, 가운데(바디)에는 옆으로 넘기는 도움말 1~3쪽,
/// 아래(푸터)에는 주소로 가져올지 파일에서 가져올지 고르는 영역이 항상 보인다.
class SentenceImportMethodDialog extends StatefulWidget {
  const SentenceImportMethodDialog({super.key, this.initialUrl = ''});

  /// 주소 칸에 미리 적어 둘 주소. 방금 가져오지 못한 주소를 다시 보여 줘서
  /// 틀린 곳만 고치면 되게 한다.
  final String initialUrl;

  @override
  State<SentenceImportMethodDialog> createState() =>
      _SentenceImportMethodDialogState();
}

class _SentenceImportMethodDialogState
    extends State<SentenceImportMethodDialog> {
  static const _pageCount = 3;

  final _pages = PageController();
  late final _url = TextEditingController(text: widget.initialUrl);
  int _page = 0;

  /// 주소 칸 아래에 적는 까닭. 고쳐 적기 시작하면 지운다.
  String? _urlError;

  void _submitUrl() {
    final text = _url.text.trim();
    final problem = sentenceImportUrlProblem(text);
    if (problem != null) {
      setState(() => _urlError = problem);
      return;
    }
    Navigator.pop(context, SentenceImportSource.url(text));
  }

  @override
  void dispose() {
    _pages.dispose();
    _url.dispose();
    super.dispose();
  }

  void _go(int page) => _pages.animateToPage(page,
      duration: const Duration(milliseconds: 220), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 가로로 눕힌 폰은 자판이 뜨면 도움말과 주소 칸을 위아래로 못 쌓는다(12-25).
    // 그때는 도움말을 왼쪽, 주소 칸과 파일 단추를 오른쪽에 둔다.
    final short = isShortScreen(context);
    final side = isSideBySide(context);
    final pages = PageView(
      key: const ValueKey('import-pages'),
      controller: _pages,
      onPageChanged: (value) => setState(() => _page = value),
      children: [
        _formatPage(colors),
        _rulesPage(colors),
        _urlHelpPage(colors),
      ],
    );
    return Dialog(
      key: const ValueKey('import-method-dialog'),
      insetPadding:
          EdgeInsets.symmetric(horizontal: 20, vertical: short ? 8 : 24),
      // 눕히면 두 칸이라 다른 창(560)보다 넓다.
      constraints: const BoxConstraints(minWidth: 280),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: side ? 720 : 440, maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _head(context),
            const Divider(height: 1),
            if (side)
              Flexible(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(children: [
                        Expanded(child: pages),
                        _pager(colors),
                      ]),
                    ),
                    Expanded(
                      child: SingleChildScrollView(child: _footer(colors)),
                    ),
                  ],
                ),
              )
            else ...[
              Flexible(child: SizedBox(height: 330, child: pages)),
              _pager(colors),
              const Divider(height: 1),
              _footer(colors),
            ],
          ],
        ),
      ),
    );
  }

  /// 헤드: 제목과 닫기 버튼.
  Widget _head(BuildContext context) => Padding(
        key: const ValueKey('import-head'),
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
        child: Row(children: [
          Expanded(
            child: Text('CSV·엑셀에서 가져오기',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
          IconButton(
            tooltip: '닫기',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ]),
      );

  /// 바디 아래: 이전·다음 버튼과 현재 쪽 표시.
  Widget _pager(ColorScheme colors) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(children: [
          IconButton(
            key: const ValueKey('import-prev'),
            tooltip: '이전',
            onPressed: _page == 0 ? null : () => _go(_page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _pageCount; i++)
                  Container(
                    width: _page == i ? 18 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color:
                          _page == i ? colors.primary : colors.outlineVariant,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
              ]),
              const SizedBox(height: 2),
              Text('${_page + 1} / $_pageCount',
                  key: const ValueKey('import-page-label'),
                  style: context.texts.labelSmall
                      .copyWith(color: colors.onSurfaceVariant)),
            ]),
          ),
          IconButton(
            key: const ValueKey('import-next'),
            tooltip: '다음',
            onPressed: _page == _pageCount - 1 ? null : () => _go(_page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ]),
      );

  /// 푸터: 주소를 입력해 가져오거나, 파일을 골라 가져온다.
  Widget _footer(ColorScheme colors) => Padding(
        key: const ValueKey('import-footer'),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('url-import-input'),
                  controller: _url,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_urlError != null) setState(() => _urlError = null);
                  },
                  onSubmitted: (_) => _submitUrl(),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: '파일 주소(URL)',
                    hintText: 'https://…',
                    errorText: _urlError,
                    errorMaxLines: 2,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('url-import-confirm'),
                onPressed: _submitUrl,
                child: Text('주소에서\n가져오기',
                    textAlign: TextAlign.center,
                    // bodySmall의 흐린 회색이 파란 버튼 위에서 잘 안 보였다
                    style: context.texts.bodySmall.copyWith(
                        color: Theme.of(context).colorScheme.onPrimary)),
              ),
            ]),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('import-from-file'),
              onPressed: () =>
                  Navigator.pop(context, const SentenceImportSource.file()),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46)),
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('파일에서 가져오기'),
            ),
          ],
        ),
      );

  /// 예시 이미지를 화면 가득 보여준다. 두 손가락으로 확대할 수 있다.
  void _showSampleImage() => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          key: const ValueKey('import-sample-viewer'),
          insetPadding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(minWidth: 280),
          child: Stack(children: [
            InteractiveViewer(
              maxScale: 4,
              child: Image.asset('assets/help/import_sample.png'),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: '닫기',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ]),
        ),
      );

  Widget _scroll(List<Widget> children) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
      );

  Widget _formatPage(ColorScheme colors) {
    const header = ['언어', '문장', '뜻', '발음', '주제'];
    const rows = [
      ['영어', 'See you', '또 봐요', '시 유', '일상'],
      ['일본어', 'ありがとう', '고마워요', '아리가토', ''],
    ];
    Widget cell(String text, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
          child: Text(text,
              style: context.texts.bodySmall.copyWith(
                  fontWeight: head ? FontWeight.w800 : FontWeight.w500,
                  color: head ? colors.onPrimaryContainer : null)),
        );
    return _scroll([
      _title('1. 엑셀·구글 시트에서 이렇게 만들어요'),
      Container(
        key: const ValueKey('import-format-sample'),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          columnWidths: const {
            // 작은 폰에서 글씨를 키워도 '언어'와 '주제'가 두 줄로 안 쪼개진다.
            0: FlexColumnWidth(1.3),
            1: FlexColumnWidth(2),
            2: FlexColumnWidth(1.7),
            3: FlexColumnWidth(1.5),
            4: FlexColumnWidth(1.3),
          },
          border: TableBorder(
              horizontalInside: BorderSide(color: colors.outlineVariant)),
          children: [
            TableRow(
              decoration: BoxDecoration(color: colors.primaryContainer),
              children: [for (final h in header) cell(h, head: true)],
            ),
            for (final row in rows)
              TableRow(children: [for (final c in row) cell(c)]),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text('실제 엑셀 화면 예시 (눌러서 크게 보기)',
          style:
              context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant)),
      const SizedBox(height: 6),
      Semantics(
          button: true,
          child: GestureDetector(
            key: const ValueKey('import-sample-image'),
            onTap: _showSampleImage,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Image.asset('assets/help/import_sample.png',
                    fit: BoxFit.fitWidth),
              ),
            ),
          )),
      const SizedBox(height: 14),
      _bullet('첫 줄은 머리글(언어, 문장, 뜻, 발음, 주제)이에요.'),
      _bullet('꼭 필요한 건 문장 열 하나예요. 나머지는 비워도 돼요.'),
      _bullet('내 문장을 내보내면 이 양식으로 나와요. 고쳐서 다시 가져오면 고친 칸만 바뀌어요.'),
    ]);
  }

  Widget _rulesPage(ColorScheme colors) => _scroll([
        _title('2. 이런 점을 알아두세요'),
        _bullet('열 이름이 맞으면 순서가 달라도 돼요. 머리글이 없으면 문장, 뜻, 발음 순서로 읽어요.'),
        _bullet('언어는 영어, 일본어, 중국어로 적어요. 비워 두면 가져올 때 보고 있던 언어로 들어가요.'),
        _bullet('주제는 ${pickableSentenceTopics.join(', ')} 중 하나로 적어요.'),
        _bullet('이미 있는 문장은 바뀐 칸만 고쳐요. 빈칸으로 둔 것은 지우지 않아요.'),
        _bullet('내보낸 파일의 "관리 번호" 열은 그대로 두세요. 문장을 고쳐도 같은 문장으로 알아봐요.'),
        _bullet('가져오기 전에 목록이 먼저 나와요. 빼고 싶은 문장은 체크를 풀고, 끝난 뒤에도 취소할 수 있어요.'),
        _bullet('CSV는 UTF-8로 저장해야 한글이 깨지지 않아요. 엑셀에서는 "CSV UTF-8"로 저장해 주세요.'),
        _bullet('엑셀(xlsx)은 첫 번째 시트만 읽어요.'),
      ]);

  Widget _urlHelpPage(ColorScheme colors) => _scroll([
        _title('3. 주소로 가져올 때'),
        _bullet('https로 시작하는 CSV·엑셀 파일 하나의 주소여야 하고, 5MB까지 가져올 수 있어요.'),
        _bullet('누구나 볼 수 있게 공유한 파일이어야 해요. 로그인이 필요한 파일은 읽을 수 없어요.'),
        const SizedBox(height: 6),
        _section('구글 스프레드시트'),
        _bullet(
            '공유를 "링크가 있는 모든 사용자 보기"로 바꾸고 공유 주소를 그대로 붙여넣어요. 시트가 여러 개면 주소의 탭 하나만 가져와요.'),
        const SizedBox(height: 6),
        _section('아이클라우드 드라이브'),
        _bullet('폴더가 아니라 파일 하나를 "링크가 있는 모든 사용자"로 공유한 주소를 붙여넣어요.'),
        _bullet('애플이 공개한 방식이 아니라서 나중에 안 될 수 있어요. 그때는 파일에서 가져오기를 써주세요.'),
      ]);

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: context.texts.labelMedium),
      );

  Widget _bullet(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 6, right: 8),
              child: Icon(Icons.circle, size: 5),
            ),
            Expanded(
                child: Text(text,
                    style: context.texts.labelMedium.copyWith(height: 1.4))),
          ],
        ),
      );
}
