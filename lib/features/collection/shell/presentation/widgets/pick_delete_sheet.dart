import 'package:flutter/material.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/widgets/sentence_topic_chips.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/calendar_date_label.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';

/// 문장·단어 탭의 '여러 개 지우기' 단추 이름.
const String pickDeleteLabel = '여러 개 지우기';

/// 문장·단어 탭의 '여러 개 주제 바꾸기' 단추 이름.
const String pickTopicLabel = '여러 개 주제 바꾸기';

/// 이보다 많으면 고르는 창에 검색 칸이 나온다. 이만큼은 한 화면 남짓이다. 홈의 문장
/// 목록, 공유할 문장 고르기와 같다.
const int pickSearchFrom = 8;

/// 고르는 줄 하나.
class PickDeleteItem {
  const PickDeleteItem({
    required this.id,
    required this.title,
    this.detail = '',
    this.addedAt,
    this.shared = false,
    this.picture,
  });

  final String id;
  final String title;
  final String detail;
  final DateTime? addedAt;

  /// 지금 둘러보기에 공유 중인 문장인지.
  final bool shared;

  /// 줄 오른쪽에 보일 그림(클립 표지).
  final Widget? picture;
}

/// 여러 개를 골라 한 번에 지운다(손님 눈 목록 36 '데2', 12-26).
///
/// 파일로 수백 개를 잘못 들여오면 하나씩 밀고 확인하는 길뿐이었다. 넣은 날마다
/// 묶어 두어, 그날 들여온 것을 한 번에 고른다.
///
/// [noun]은 '문장'·'단어', [lost]는 함께 사라지는 것이다. [remove]는 지운 id를
/// 돌려준다. [items]는 화면에 보이던 차례 그대로 준다.
Future<void> showPickDeleteSheet(
  BuildContext context, {
  required String noun,
  required String lost,
  required List<PickDeleteItem> items,
  required Future<Set<String>> Function(Set<String> ids) remove,
  required Future<void> Function(Set<String> ids) restore,
  String sharedUndone = undoneMessage,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await showAppSheet<({Set<String> removed, int failed})>(
    context: context,
    builder: (_) =>
        _PickDeleteSheet(noun: noun, lost: lost, items: items, remove: remove),
  );
  if (result == null) return;
  final (:removed, :failed) = result;
  final sharedGone =
      items.any((item) => item.shared && removed.contains(item.id));
  showUndoToast(
    messenger,
    failed == 0
        ? '$noun ${removed.length}개를 지웠어요.'
        : '$noun ${removed.length}개를 지웠고, $failed개는 지우지 못했어요.',
    undone: sharedGone ? sharedUndone : undoneMessage,
    onUndo: () => restore(removed),
  );
}

/// 여러 문장이나 단어를 골라 한 번에 주제를 붙인다(손님 눈 목록 43 '허3', 12-27).
///
/// [noun]은 '문장'·'단어', [none]은 주제가 없을 때의 값이다. [before]는 id와 지금
/// 주제로, 되돌릴 때 쓴다. [apply]는 바꾼 id를 돌려준다.
Future<void> showPickTopicSheet(
  BuildContext context, {
  String noun = '문장',
  String none = myOwnSentenceTopic,
  required List<PickDeleteItem> items,
  required Map<String, String> before,
  required Future<Set<String>> Function(Map<String, String> topics) apply,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result =
      await showAppSheet<({Set<String> changed, int failed, String topic})>(
    context: context,
    builder: (_) => _PickDeleteSheet(
      noun: noun,
      noTopic: none,
      canClearTopic: before.values.any((topic) => topic != none),
      items: items,
      setTopic: (ids, topic) => apply({for (final id in ids) id: topic}),
    ),
  );
  if (result == null) return;
  final (:changed, :failed, :topic) = result;
  final count = '$noun ${changed.length}개';
  final done =
      topic == none ? '$count의 주제를 뗐어요.' : "$count를 '$topic' 주제로 옮겼어요.";
  showUndoToast(
    messenger,
    failed == 0 ? done : '$done $failed개는 바꾸지 못했어요.',
    onUndo: () async {
      final back = await apply({for (final id in changed) id: before[id]!});
      if (back.length < changed.length) throw StateError('undo rejected');
    },
  );
}

/// 여러 개를 고르기만 한다. 고른 것으로 무엇을 할지는 부른 쪽이 정한다. 클립은
/// 지우면 되돌릴 수 없고 폴더를 고르는 창이 이어져서, 문장·단어와 끝이 다르다.
///
/// [title]은 창 이름, [go]는 고른 수를 받아 단추에 적을 말이다. [confirm]은 단추를
/// 누른 뒤 이 창 위에서 묻거나 더 고르게 하고, false면 고른 것을 둔 채 머문다.
Future<Set<String>?> showPickSheet(
  BuildContext context, {
  required String noun,
  required String title,
  required String Function(int count) go,
  required List<PickDeleteItem> items,
  required Future<bool> Function(BuildContext context, Set<String> ids) confirm,
  bool danger = false,
}) =>
    showAppSheet<Set<String>>(
      context: context,
      builder: (_) => _PickDeleteSheet(
        noun: noun,
        items: items,
        only: (title: title, go: go, danger: danger, confirm: confirm),
      ),
    );

typedef _PickOnly = ({
  String title,
  String Function(int count) go,
  bool danger,
  Future<bool> Function(BuildContext context, Set<String> ids) confirm,
});

class _PickDeleteSheet extends StatefulWidget {
  const _PickDeleteSheet({
    required this.noun,
    this.lost = '',
    required this.items,
    this.remove,
    this.setTopic,
    this.noTopic = myOwnSentenceTopic,
    this.canClearTopic = false,
    this.only,
  });

  final String noun;
  final String lost;
  final List<PickDeleteItem> items;
  final Future<Set<String>> Function(Set<String> ids)? remove;

  /// 주면 지우는 대신 주제를 붙인다.
  final Future<Set<String>> Function(Set<String> ids, String topic)? setTopic;

  /// 주면 고르기만 하고 고른 id를 돌려준다.
  final _PickOnly? only;

  /// 주제를 떼면 넣을 값.
  final String noTopic;

  /// 주제가 붙은 것이 하나라도 있는지. 없으면 떼는 '없음' 칩을 안 보인다.
  final bool canClearTopic;

  @override
  State<_PickDeleteSheet> createState() => _PickDeleteSheetState();
}

class _PickDeleteSheetState extends State<_PickDeleteSheet> {
  final _picked = <String>{};
  bool _removing = false;
  bool _failed = false;

  /// 붙일 주제. 아직 고르지 않았으면 null이다.
  String? _topic;

  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  final _scroll = ScrollController();

  /// 지금 보이는 것. 찾는 중이면 찾은 것만이고, 고른 것은 안 보여도 그대로다.
  late List<PickDeleteItem> _shown = widget.items;

  /// 넣은 날의 이름과 그날 넣은 것들. 날을 모르는 오래된 것은 맨 끝에 모은다.
  late Map<String, List<PickDeleteItem>> _days = _groupByDay();

  /// 날 이름(String)과 줄([PickDeleteItem])을 보이는 차례로 편 것.
  late List<Object> _rows = _flatten();

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _search() {
    setState(() {
      _shown = searchTyping(
              _query.text,
              (has) => [
                    for (final item in widget.items)
                      if (has(item.title) || has(item.detail)) item
                  ],
              isEmpty: (found) => found.isEmpty) ??
          widget.items;
      _days = _groupByDay();
      _rows = _flatten();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  List<Object> _flatten() => [
        for (final MapEntry(key: day, value: items) in _days.entries) ...[
          // 넣은 날을 하나도 모르면 '그 전'이라고 적어도 알려 주는 것이 없다.
          if (_days.length > 1 || day != _undated) day,
          ...items,
        ],
      ];

  static const _undated = '그 전';

  Map<String, List<PickDeleteItem>> _groupByDay() {
    final now = DateTime.now();
    final days = <String, List<PickDeleteItem>>{};
    final undated = <PickDeleteItem>[];
    for (final item in _shown) {
      final at = item.addedAt;
      if (at == null) {
        undated.add(item);
      } else {
        (days[calendarDateLabel(at, now)] ??= []).add(item);
      }
    }
    if (undated.isNotEmpty) days[_undated] = undated;
    return days;
  }

  void _pick(Iterable<PickDeleteItem> items, bool on) {
    // 찾아서 고르면 자판을 내려, 아래 단추가 바로 보이게 한다.
    _queryFocus.unfocus();
    setState(() {
      _failed = false;
      final ids = [for (final item in items) item.id];
      on ? _picked.addAll(ids) : _picked.removeAll(ids);
    });
  }

  Future<void> _handOver() async {
    final ids = {..._picked};
    if (await widget.only!.confirm(context, ids) && mounted) {
      Navigator.of(context).pop(ids);
    }
  }

  Future<void> _remove() async {
    if (!await _confirm() || !mounted) return;
    setState(() {
      _removing = true;
      _failed = false;
    });
    var removed = <String>{};
    try {
      removed = await widget.remove!({..._picked});
    } catch (_) {/* 아래에서 알린다 */}
    if (!mounted) return;
    if (removed.isEmpty) {
      setState(() {
        _removing = false;
        _failed = true;
      });
      return;
    }
    Navigator.of(context)
        .pop((removed: removed, failed: _picked.length - removed.length));
  }

  Future<void> _applyTopic() async {
    final topic = _topic!;
    setState(() {
      _removing = true;
      _failed = false;
    });
    var changed = <String>{};
    try {
      changed = await widget.setTopic!({..._picked}, topic);
    } catch (_) {/* 아래에서 알린다 */}
    if (!mounted) return;
    if (changed.isEmpty) {
      setState(() {
        _removing = false;
        _failed = true;
      });
      return;
    }
    Navigator.of(context).pop((
      changed: changed,
      failed: _picked.length - changed.length,
      topic: topic,
    ));
  }

  Future<bool> _confirm() async {
    final shared = widget.items
        .where((item) => item.shared && _picked.contains(item.id))
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('pick-delete-confirm'),
        title: Text('${widget.noun} ${_picked.length}개를 지울까요?'),
        content: Text([
          '${widget.lost}도 함께 사라져요.',
          if (shared > 0) '공유 중인 $shared개는 둘러보기에서도 사라지고 좋아요 수와 가져간 수도 없어져요.',
        ].join('\n')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
            key: const ValueKey('pick-delete-ok'),
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final all = _shown.every((item) => _picked.contains(item.id));
    final searched = _query.text.trim().isNotEmpty && _shown.isNotEmpty;
    // 자판이 뜨면 남는 자리를 찾은 것에 준다.
    final typing =
        !isSideBySide(context) && MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_removing,
      child: SafeArea(
        top: false,
        child: SheetSearchLayout(
          headGap: 0,
          head: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
            child: Row(children: [
              Expanded(
                child: Text(
                    widget.only?.title ??
                        (widget.setTopic != null
                            ? '주제를 바꿀 ${widget.noun}'
                            : '지울 ${widget.noun}'),
                    style: context.texts.titleLarge),
              ),
              TextButton(
                key: const ValueKey('pick-delete-all'),
                onPressed: _removing || _shown.isEmpty
                    ? null
                    : () => _pick(_shown, !all),
                child: Text(switch ((searched, all && _shown.isNotEmpty)) {
                  (false, false) => '전체 선택',
                  (false, true) => '전체 해제',
                  (true, false) => '${_shown.length}개 선택',
                  (true, true) => '${_shown.length}개 해제',
                }),
              ),
            ]),
          ),
          field: widget.items.length > pickSearchFrom
              ? _searchField()
              : const SizedBox.shrink(),
          results: Column(children: [
            const Divider(height: 1),
            Expanded(
              child: _shown.isEmpty
                  ? Center(
                      child: Text('검색 결과가 없어요.',
                          style: context.texts.bodyMedium
                              .copyWith(color: colors.onSurfaceVariant)))
                  : ListView.builder(
                      key: const ValueKey('pick-delete-list'),
                      controller: _scroll,
                      itemCount: _rows.length,
                      itemBuilder: (context, index) => switch (_rows[index]) {
                        final PickDeleteItem item => _itemRow(item),
                        final row => _dayRow(row as String, colors),
                      },
                    ),
            ),
            const Divider(height: 1),
          ]),
          footer: typing ? null : _footer(colors),
        ),
      ),
    );
  }

  Widget _searchField() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TextField(
          key: const ValueKey('pick-search'),
          controller: _query,
          focusNode: _queryFocus,
          enabled: !_removing,
          textInputAction: TextInputAction.search,
          onChanged: (_) => _search(),
          decoration: InputDecoration(
            hintText: '${widget.noun} 검색',
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '검색어 지우기',
                    onPressed: () {
                      _query.clear();
                      _search();
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
      );

  Widget _footer(ColorScheme colors) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(children: [
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                widget.setTopic != null
                    ? '주제를 바꾸지 못했어요. 다시 시도해 주세요.'
                    : '지우지 못했어요. 다시 시도해 주세요.',
                key: const ValueKey('pick-delete-failed'),
                style: context.texts.bodySmall.copyWith(color: colors.error),
              ),
            ),
          if (widget.setTopic != null)
            ..._topicButtons()
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('pick-delete-go'),
                style: widget.only?.danger ?? true
                    ? FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                        disabledForegroundColor: colors.onSurfaceVariant)
                    : FilledButton.styleFrom(
                        disabledForegroundColor: colors.onSurfaceVariant),
                onPressed: _picked.isEmpty || _removing
                    ? null
                    : widget.only == null
                        ? _remove
                        : _handOver,
                child: Text(_removing
                    ? '지우는 중…'
                    : _picked.isEmpty
                        ? '${eulReul(widget.noun)} 골라 주세요'
                        : widget.only?.go(_picked.length) ??
                            '${_picked.length}개 지우기'),
              ),
            ),
        ]),
      );

  List<Widget> _topicButtons() => [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SentenceTopicChips(
            topic: _topic ?? '',
            canClear: widget.canClearTopic,
            none: widget.noTopic,
            onChanged: _removing
                ? null
                // '없음'이 없을 때 고른 칩을 다시 누르면 고르기 전으로 돌아간다.
                : (next) => setState(() => _topic =
                    next == widget.noTopic && !widget.canClearTopic
                        ? null
                        : next),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('pick-topic-go'),
            style: FilledButton.styleFrom(
                disabledForegroundColor:
                    Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _picked.isEmpty || _topic == null || _removing
                ? null
                : _applyTopic,
            child: Text(_topicGoLabel),
          ),
        ),
      ];

  /// 누르면 될 일. 아직 못 누르면 무엇을 골라야 하는지 적는다. 전에는 단어를 고르고
  /// 주제를 안 고르면 '1개 바꾸기'가 까닭 없이 꺼져 있었다(12-29).
  String get _topicGoLabel {
    if (_removing) return '바꾸는 중…';
    if (_picked.isEmpty) return '${eulReul(widget.noun)} 골라 주세요';
    return switch (_topic) {
      null => '주제를 골라 주세요',
      final topic when topic == widget.noTopic => '${_picked.length}개 주제 떼기',
      final topic => "${_picked.length}개 '$topic' 주제로 바꾸기",
    };
  }

  Widget _dayRow(String day, ColorScheme colors) {
    final items = _days[day]!;
    // 하나뿐인 날은 아래 줄과, 하루뿐이면 '전체 선택'과 같은 일이라 날짜만 적는다.
    // 하나씩 모은 사람에게는 체크가 줄마다 둘씩이었다(12-29).
    if (items.length == 1 || _days.length == 1) {
      return Container(
        key: ValueKey('pick-delete-day-$day'),
        color: colors.surfaceContainerHighest,
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
        child: Text(items.length == 1 ? day : '$day · ${items.length}개',
            style: context.texts.labelLarge
                .copyWith(color: colors.onSurfaceVariant)),
      );
    }
    final picked = items.where((item) => _picked.contains(item.id)).length;
    return Material(
      color: colors.surfaceContainerHighest,
      child: CheckboxListTile(
        key: ValueKey('pick-delete-day-$day'),
        dense: true,
        tristate: true,
        controlAffinity: ListTileControlAffinity.leading,
        value: picked == 0
            ? false
            : picked == items.length
                ? true
                : null,
        onChanged:
            _removing ? null : (_) => _pick(items, picked < items.length),
        title: Text('$day · ${items.length}개',
            style: context.texts.labelLarge.copyWith(color: colors.onSurface)),
      ),
    );
  }

  Widget _itemRow(PickDeleteItem item) => CheckboxListTile(
        key: ValueKey('pick-delete-${item.id}'),
        controlAffinity: ListTileControlAffinity.leading,
        value: _picked.contains(item.id),
        onChanged: _removing ? null : (value) => _pick([item], value == true),
        secondary: item.picture,
        // 클립은 앞이 같은 제목('… 1화', '… 2화')이 흔해 두 줄까지 보인다.
        title: Text(item.title,
            maxLines: item.picture == null ? 1 : 2,
            overflow: TextOverflow.ellipsis),
        subtitle: item.detail.isEmpty && !item.shared
            ? null
            : Text(
                [
                  if (item.shared) '공유 중',
                  if (item.detail.isNotEmpty) item.detail,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
      );
}
