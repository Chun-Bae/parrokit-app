import 'package:flutter/material.dart';
import 'package:parrokit/core/content/sentence_import_plan.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 가져오기 시트에서 "완료"로 확정한 결과. 취소하거나 닫으면 시트는 null을 돌려준다.
/// 가져올 문장을 하나도 고르지 않고 눌렀을 때(5차).
const String importNeedsPickHint = '가져올 문장을 하나 이상 골라 주세요.';

/// 가져오기가 끝난 뒤, 방금 가져온 것을 되돌리는 단추. 전에는 '취소'라 적고
/// 그 뜻을 글로 풀었다(12-28).
const String importUndoLabel = '되돌리기';

/// 한 번에 옮기는 문장 수. 취소는 옮기던 묶음까지 마치고 멈춘다.
const int importBatchSize = 50;

class SentenceImportResult {
  const SentenceImportResult({required this.added, this.edited = 0});

  final int added;

  /// 이미 있던 문장 가운데 고친 수.
  final int edited;
}

/// '2개를 가져오고 3개를 고쳤어요.'
String importedCountMessage({required int added, required int edited}) =>
    edited == 0
        ? '$added개를 가져왔어요.'
        : added == 0
            ? '$edited개를 고쳤어요.'
            : '$added개를 가져오고 $edited개를 고쳤어요.';

/// 파일·주소에서 읽은 문장을 바로 등록하지 않고 목록으로 먼저 보여준다.
/// 빼고 싶은 문장은 체크를 풀고, "가져오기"를 누르면 [batchSize]개씩 옮기며 진행
/// 상황을 보여준다.
/// 다 옮기면 "완료"로 확정하거나 "취소"로 방금 가져온 문장을 모두 되돌릴 수 있다.
///
/// [addSome]은 문장들을 등록하고 새 문장의 id를 같은 차례로 돌려준다. 이미 있어서
/// 등록하지 않은 것은 null이다. 던지면 그 묶음은 모두 못 가져온 것으로 본다.
/// [removeSome]은 [addSome]이 돌려준 id의 문장들을 지운다.
///
/// [edits]는 이미 있는 문장을 고치는 줄이다([planImportEdits]). [editSome]은
/// 문장 id마다 바꿀 칸을 적고, 바꾼 id를 돌려준다. 되돌릴 때도 쓴다.
Future<SentenceImportResult?> showSentenceImportSheet(
  BuildContext context, {
  required List<ImportedSentence> items,
  required String defaultLanguage,
  required Set<String> existingKeys,
  required Future<List<String?>> Function(List<ImportedSentence> items) addSome,
  required Future<void> Function(Set<String> ids) removeSome,
  Map<int, SentenceImportEdit> edits = const {},
  Future<Set<String>> Function(Map<String, SentenceChange> changes)? editSome,
  int batchSize = importBatchSize,
}) =>
    // 탭 바는 UiKitView로 띄운 네이티브 뷰라 프레임 밖 위쪽에 그림자를
    // 드리우고, 그게 시트 위로 희미한 가로선으로 비친다(5차). 공통 시트와
    // 같게 시트가 떠 있는 동안은 탭 바를 숨긴다.
    withNavBarHiddenForSheet(
        Navigator.of(context, rootNavigator: true),
        () =>
            // 다른 시트와 달리 공통 showAppSheet를 쓰지 않는다. 이 시트는 가져오는
            // 동안 루트에 진행 창을 띄웠다 닫는데, 공통 시트로 바꾸면 중첩 내비게이터
            // 안에서 진행 창이 닫히지 않고 남았다(회귀 테스트가 멈춤). 원인을 찾기
            // 전까지 예전 설정을 그대로 둔다. 화면은 거의 전체 높이라 탭 바와 겹치는
            // 문제는 적다.
            showModalBottomSheet<SentenceImportResult>(
              context: context,
              // 창 밖 어두운 곳의 이름. 안 주면 화면 읽기가 '스크림'이라고 읽는다
              // (손님 눈 목록 8 '누', 12-24 에뮬레이터).
              barrierLabel: '창 닫기',
              useRootNavigator: true,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              enableDrag: false,
              builder: (context) => SentenceImportSheet(
                items: items,
                defaultLanguage: defaultLanguage,
                existingKeys: existingKeys,
                addSome: addSome,
                removeSome: removeSome,
                edits: edits,
                editSome: editSome,
                batchSize: batchSize,
              ),
            ));

/// 언어와 문장으로 같은 문장인지 가리는 키.
String sentenceImportKey(String language, String text) =>
    '$language\u0000${text.trim()}';

/// 외국어 이름을 오른쪽에 작은 칩으로 보여준다.
class _LanguageChip extends StatelessWidget {
  const _LanguageChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('import-language-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Text(label,
          style: context.texts.labelSmall
              .copyWith(color: colors.onSecondaryContainer)),
    );
  }
}

enum _Phase { select, running, done, undoing }

enum _ItemState { pending, adding, added, edited, skipped, failed }

class SentenceImportSheet extends StatefulWidget {
  const SentenceImportSheet({
    super.key,
    required this.items,
    required this.defaultLanguage,
    required this.existingKeys,
    required this.addSome,
    required this.removeSome,
    this.edits = const {},
    this.editSome,
    this.batchSize = importBatchSize,
  });

  final List<ImportedSentence> items;
  final String defaultLanguage;
  final Set<String> existingKeys;
  final Future<List<String?>> Function(List<ImportedSentence> items) addSome;
  final Future<void> Function(Set<String> ids) removeSome;
  final Map<int, SentenceImportEdit> edits;
  final Future<Set<String>> Function(Map<String, SentenceChange> changes)?
      editSome;
  final int batchSize;

  @override
  State<SentenceImportSheet> createState() => _SentenceImportSheetState();
}

class _SentenceImportSheetState extends State<SentenceImportSheet> {
  static const _rowHeight = 68.0;

  final _scroll = ScrollController();
  _Phase _phase = _Phase.select;

  /// 가져올 문장으로 고른 항목의 번호. 이미 있는 문장은 고를 수 없다.
  late final Set<int> _selected;

  /// 이미 내 문장에 있거나 파일 안에서 앞에 같은 문장이 있는 항목.
  late final Set<int> _duplicates;

  /// 고르는 목록의 차례. 이미 있는 문장은 맨 아래에 둔다. 내보낸 파일에서 셋만
  /// 고쳐 오면 나머지 수백 개 사이에서 그 셋을 찾아야 했다.
  late final List<int> _order;

  /// 옮기는 순서(고른 항목)와 항목별 상태, 새로 등록한 문장의 id.
  List<int> _queue = const [];
  final Map<int, _ItemState> _states = {};
  final Map<int, String> _addedIds = {};
  int _processed = 0;

  /// 옮기는 도중 취소를 눌렀는지. 지금 옮기는 묶음까지만 마치고 멈춘다.
  bool _cancelRequested = false;

  /// 고른 것이 없을 때 적어 두는 안내(5차 369).
  ///
  /// 전에는 토스트로 알렸는데 이 화면은 바텀시트라 시트가 아래를 덮어
  /// 보이지 않았다(368에서 단어 시트로 확인). 시트 안에 적는다.
  bool _showPickHint = false;

  /// 도중에 취소해서 옮기지 않은 문장 수.
  int _notStarted = 0;

  String _languageOf(ImportedSentence item) =>
      item.language.isEmpty ? widget.defaultLanguage : item.language;

  @override
  void initState() {
    super.initState();
    final seen = <String>{...widget.existingKeys};
    _duplicates = {};
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      final change = widget.edits[i]?.change;
      // 뜻만 고치는 줄은 문장이 원래 있던 것과 같다.
      if (change != null && change.text == null && change.language == null) {
        continue;
      }
      if (!seen.add(sentenceImportKey(_languageOf(item), item.text))) {
        _duplicates.add(i);
      }
    }
    final fresh = [
      for (var i = 0; i < widget.items.length; i++)
        if (!_duplicates.contains(i)) i,
    ];
    _order = [...fresh, ..._duplicates];
    _selected = {
      for (final i in fresh)
        if (widget.edits[i]?.safe ?? true) i,
    };
  }

  @override
  void dispose() {
    KeepScreenOn.set(this, false);
    _scroll.dispose();
    super.dispose();
  }

  bool get _busy => _phase == _Phase.running || _phase == _Phase.undoing;

  int _count(_ItemState state) =>
      _states.values.where((s) => s == state).length;

  int get _addedCount => _count(_ItemState.added);
  int get _editedCount => _count(_ItemState.edited);

  void _scrollTo(int position) {
    if (!_scroll.hasClients) return;
    final target = (position * _rowHeight - _rowHeight * 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
  }

  Future<void> _start() async {
    final queue = (_selected.toList()..sort());
    setState(() {
      _queue = queue;
      _phase = _Phase.running;
      _processed = 0;
      for (final i in queue) {
        _states[i] = _ItemState.pending;
      }
    });
    // 수백 문장이면 몇 분 걸린다. 그동안 화면이 꺼지지 않게 한다('주2').
    KeepScreenOn.set(this, true);
    var stopped = false;
    for (var from = 0; from < queue.length; from += widget.batchSize) {
      if (!mounted) return;
      if (_cancelRequested) {
        // 취소를 눌렀으면 여기까지 옮긴 문장만 남기고 멈춘다.
        stopped = true;
        _queue = queue.sublist(0, from);
        _notStarted = queue.length - from;
        break;
      }
      final part = queue.skip(from).take(widget.batchSize).toList();
      setState(() {
        for (final index in part) {
          _states[index] = _ItemState.adding;
        }
      });
      _scrollTo(from);
      final adds = [
        for (final i in part)
          if (!widget.edits.containsKey(i)) i
      ];
      List<String?>? ids;
      try {
        ids = adds.isEmpty
            ? const []
            : await widget.addSome([for (final i in adds) widget.items[i]]);
      } catch (_) {/* 이 묶음은 못 가져왔다 */}
      final edited = await _edit({
        for (final i in part)
          if (widget.edits[i] case final edit?) edit.before.id: edit.change,
      });
      if (!mounted) return;
      setState(() {
        for (final (at, index) in adds.indexed) {
          final id = ids?[at];
          if (id != null) _addedIds[index] = id;
          _states[index] = ids == null
              ? _ItemState.failed
              : id == null
                  ? _ItemState.skipped
                  : _ItemState.added;
        }
        for (final index in part) {
          if (widget.edits[index] case final edit?) {
            _states[index] = edited.contains(edit.before.id)
                ? _ItemState.edited
                : _ItemState.failed;
          }
        }
        _processed = from + part.length;
      });
    }
    if (!mounted) return;
    // 마지막 묶음을 옮기는 중에 취소를 눌렀다면 모두 옮긴 것으로 본다.
    setState(() {
      if (stopped) _scrollTo(0);
      _phase = _Phase.done;
    });
    KeepScreenOn.set(this, false);
  }

  /// 고친 문장의 id를 돌려준다. 못 고친 묶음은 빠진다.
  Future<Set<String>> _edit(Map<String, SentenceChange> changes) async {
    if (changes.isEmpty) return const {};
    try {
      return await widget.editSome!(changes);
    } catch (_) {
      return const {};
    }
  }

  /// 방금 가져온 문장을 모두 지우고 고르는 목록으로 돌아간다. 고친 문장은 고치기
  /// 전으로 되돌린다.
  /// 고른 상태는 그대로라서, 잘못 고른 문장만 빼고 다시 가져올 수 있다.
  Future<void> _undo() async {
    final targets = _addedIds.values.toList();
    final edited = [
      for (final MapEntry(key: i, value: state) in _states.entries)
        if (state == _ItemState.edited) widget.edits[i]!,
    ];
    setState(() {
      _phase = _Phase.undoing;
      _processed = 0;
    });
    KeepScreenOn.set(this, true);
    for (var from = 0; from < targets.length; from += widget.batchSize) {
      final part = targets.skip(from).take(widget.batchSize).toSet();
      try {
        await widget.removeSome(part);
      } catch (_) {/* 지우지 못한 문장은 그대로 남는다. */}
      if (!mounted) return;
      setState(() => _processed = from + part.length);
    }
    for (var from = 0; from < edited.length; from += widget.batchSize) {
      final part = edited.skip(from).take(widget.batchSize);
      await _edit({for (final edit in part) edit.before.id: edit.undo});
      if (!mounted) return;
      setState(() => _processed = targets.length + from + part.length);
    }
    if (!mounted) return;
    setState(() {
      _phase = _Phase.select;
      _queue = const [];
      _states.clear();
      _addedIds.clear();
      _processed = 0;
      _notStarted = 0;
      _cancelRequested = false;
    });
    KeepScreenOn.set(this, false);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _finish() => Navigator.of(context)
      .pop(SentenceImportResult(added: _addedCount, edited: _editedCount));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = MediaQuery.sizeOf(context).height * 0.82;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        // 완료 상태에서 밖을 눌러 닫으면 가져온 그대로 확정한다.
      },
      child: SizedBox(
        key: const ValueKey('import-sheet'),
        height: height,
        child: Column(
          children: [
            _header(colors),
            const Divider(height: 1),
            Expanded(child: _list(colors)),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
              child: _footer(colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(ColorScheme colors) {
    final total = widget.items.length - _duplicates.length;
    final title = switch (_phase) {
      _Phase.select => '가져올 문장 $total개',
      // 단추와 안내는 '가져오기'인데 제목만 '옮기기'였다(손님 눈 목록 8 '누').
      _Phase.running => '문장을 가져오는 중이에요',
      _Phase.done => _notStarted > 0 ? '여기까지 가져왔어요' : '가져오기가 끝났어요',
      _Phase.undoing => '가져온 문장을 되돌리는 중이에요',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.texts.titleLarge),
              // 전에는 늘 '빼고 싶은 문장은 체크를 풀어주세요.'가 적혀 있었다.
              // 줄마다의 체크 칸과 옆의 '전체 해제'가 같은 말을 한다(12-28).
              // 겹쳐서 빠지는 것이 있을 때만 그 수를 알린다.
              if (_phase == _Phase.select && _duplicates.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  '이미 있는 ${_duplicates.length}개는 제외돼요.',
                  key: const ValueKey('import-duplicates-note'),
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        if (_phase == _Phase.select)
          TextButton(
            key: const ValueKey('import-toggle-all'),
            onPressed: () => setState(() {
              if (_selected.length == total) {
                _selected.clear();
              } else {
                _selected
                  ..clear()
                  ..addAll(_order.take(total));
              }
            }),
            child: Text(_selected.length == total ? '전체 해제' : '전체 선택'),
          ),
      ]),
    );
  }

  Widget _list(ColorScheme colors) {
    final selecting = _phase == _Phase.select;
    final count = selecting ? widget.items.length : _queue.length;
    return ListView.builder(
      key: const ValueKey('import-list'),
      controller: _scroll,
      itemExtent: _rowHeight,
      itemCount: count,
      itemBuilder: (context, position) {
        final index = selecting ? _order[position] : _queue[position];
        final item = widget.items[index];
        final duplicate = _duplicates.contains(index);
        final edit = duplicate ? null : widget.edits[index];
        final detail = [
          if (edit != null)
            edit.label
          else if (item.translation.isNotEmpty)
            item.translation,
          if (selecting && duplicate) '이미 있어요',
        ].join(' · ');
        final chip = _LanguageChip(_languageOf(item));
        if (selecting) {
          return CheckboxListTile(
            key: ValueKey('import-item-$index'),
            value: _selected.contains(index),
            onChanged: duplicate
                ? null
                : (value) => setState(() => value == true
                    ? _selected.add(index)
                    : _selected.remove(index)),
            controlAffinity: ListTileControlAffinity.leading,
            title:
                Text(item.text, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle:
                Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
            secondary: chip,
          );
        }
        final state = _states[index] ?? _ItemState.pending;
        return ListTile(
          key: ValueKey('import-item-$index'),
          leading: SizedBox(
              width: 24, height: 24, child: Center(child: _stateIcon(state))),
          title: Text(item.text, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              state == _ItemState.skipped
                  ? [if (detail.isNotEmpty) detail, '이미 있어요'].join(' · ')
                  : detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          trailing: chip,
        );
      },
    );
  }

  Widget _stateIcon(_ItemState state) => switch (state) {
        _ItemState.pending =>
          const Icon(Icons.radio_button_unchecked, size: 20),
        _ItemState.adding => const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)),
        _ItemState.added || _ItemState.edited => Icon(
            Icons.check_circle_rounded,
            size: 20,
            color: Theme.of(context).colorScheme.primary),
        _ItemState.skipped => const Icon(Icons.remove_circle_outline, size: 20),
        _ItemState.failed => Icon(Icons.error_outline_rounded,
            size: 20, color: Theme.of(context).colorScheme.error),
      };

  Widget _footer(ColorScheme colors) {
    switch (_phase) {
      case _Phase.select:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          if (_showPickHint && _selected.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                importNeedsPickHint,
                key: const ValueKey('import-pick-hint'),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: colors.error),
              ),
            ),
          Row(children: [
            TextButton(
              key: const ValueKey('import-cancel'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('취소'),
            ),
            const Spacer(),
            FilledButton(
              key: const ValueKey('import-start'),
              // 하나도 안 골랐으면 눌러도 아무 일이 없었다. 까닭을 알린다(5차).
              onPressed: _selected.isEmpty
                  ? () => setState(() => _showPickHint = true)
                  : _start,
              style: _selected.isEmpty
                  ? FilledButton.styleFrom(
                      backgroundColor: colors.primary.withValues(alpha: 0.4))
                  : null,
              child: Text('${_selected.length}개 가져오기'),
            ),
          ]),
        ]);
      case _Phase.running:
      case _Phase.undoing:
        final running = _phase == _Phase.running;
        final total = _phase == _Phase.running
            ? _queue.length
            : _addedIds.length + _editedCount;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(
                value: total == 0 ? null : _processed / total),
            const SizedBox(height: 8),
            const SizedBox(height: 0),
            Row(children: [
              Text(
                  _cancelRequested && running
                      ? '멈추는 중… $_processed / $total'
                      : '$_processed / $total',
                  key: const ValueKey('import-progress-count'),
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant)),
              const Spacer(),
              if (running)
                TextButton(
                  key: const ValueKey('import-running-cancel'),
                  onPressed: _cancelRequested
                      ? null
                      : () => setState(() => _cancelRequested = true),
                  child: const Text('취소'),
                ),
            ]),
          ],
        );
      case _Phase.done:
        final skipped = _count(_ItemState.skipped);
        final failed = _count(_ItemState.failed);
        final done =
            importedCountMessage(added: _addedCount, edited: _editedCount);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                _notStarted > 0 ? '도중에 멈췄어요. 여기까지 $done' : done,
                if (_notStarted > 0) '나머지 $_notStarted개는 가져오지 않았어요.',
                if (skipped > 0) '이미 있는 $skipped개는 건너뛰었어요.',
                if (failed > 0) '$failed개는 가져오지 못했어요.',
              ].join(' '),
              key: const ValueKey('import-summary'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            // 전에는 단추가 '취소'·'완료'였고, 그 위에 '"취소"를 누르면 방금 가져온
            // 문장을 되돌리고 목록으로 돌아가요.'라고 단추 뜻을 풀어 적었다(12-28).
            // 하는 일을 단추 이름으로 적는다.
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('import-undo'),
                  onPressed:
                      _addedIds.isEmpty && _editedCount == 0 ? null : _undo,
                  child: const Text(importUndoLabel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('import-done'),
                  onPressed: _finish,
                  child: const Text('완료'),
                ),
              ),
            ]),
          ],
        );
    }
  }
}
