import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

import 'folder_tree.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/library/presentation/folder_name_rules.dart';

/// 폴더 고르기. 폴더 경로('여행/일본')는 저장 방식일 뿐이라 사용자가 '/'를 직접
/// 칠 일이 없게 한다(5차, 사용자 의견). 있는 폴더를 트리로 보여주고 눌러서 고르며,
/// 줄의 + 로 그 안에 새 폴더를 만든다. 고른 경로를 돌려준다.
Future<String?> showFolderPicker(
  BuildContext context, {
  required Iterable<String> existingNames,
  String? selected,
}) =>
    showAppSheet<String>(
      context: context,
      builder: (_) => _FolderPickerSheet(
        existingNames: existingNames.toList(),
        selected: selected == null ? null : normalizeFolderPath(selected),
      ),
    );

/// 새 폴더 이름을 받는다. '/'는 경로 구분이라 쓸 수 없다. [parentName]이 있으면
/// 그 안에 만든다는 것을 제목으로 알려준다.
///
/// [createsNow]면 '만들기'를 누르는 대로 폴더가 생긴다(보관함의 '새 폴더').
/// 아니면 클립 만들기의 폴더 고르기처럼 첫 클립을 저장할 때 생긴다.
///
/// [taken]은 같은 자리에 이미 있는 폴더 이름들. 겹치면 창을 닫지 않고 알린다.
Future<String?> showNewFolderDialog(BuildContext context,
        {String? parentName,
        bool createsNow = false,
        Iterable<String> taken = const []}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NewFolderDialog(
          parentName: parentName, createsNow: createsNow, taken: taken),
    );

/// 폴더 이름 바꾸기. [currentName]을 채워 열고 새 이름(마지막 칸)을 돌려준다.
Future<String?> showRenameFolderDialog(BuildContext context,
        {required String currentName, Iterable<String> taken = const []}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NewFolderDialog(
          initialName: currentName, renaming: true, taken: taken),
    );

class _FolderPickerSheet extends StatefulWidget {
  const _FolderPickerSheet({required this.existingNames, this.selected});

  final List<String> existingNames;
  final String? selected;

  @override
  State<_FolderPickerSheet> createState() => _FolderPickerSheetState();
}

class _FolderPickerSheetState extends State<_FolderPickerSheet> {
  List<ClipFolder> get _roots {
    // 방금 만들어 고른 폴더는 첫 클립을 저장할 때까지 목록에 없다. 다시 열면
    // 사라진 것처럼 보였고, 그 안에 폴더를 또 만들 수도 없었다(12-26).
    final names = [
      ...widget.existingNames,
      if (widget.selected case final selected?) selected,
    ];
    // 빈 폴더도 고를 수 있게 이름마다 1을 준다(트리는 빈 폴더를 빼므로).
    final (roots, _) = buildFolderTree(
      [for (var i = 0; i < names.length; i++) (i, names[i])],
      {for (var i = 0; i < names.length; i++) i: 1},
    );
    return roots;
  }

  Future<void> _create(ClipFolder? parent) async {
    final name = await showNewFolderDialog(context,
        parentName: parent?.name,
        taken: (parent?.children ?? _roots).map((f) => f.name));
    if (!mounted || name == null) return;
    final path = parent == null ? name : '${parent.path}/$name';
    Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    void add(ClipFolder folder, int depth) {
      final selected = folder.path == widget.selected;
      rows.add(Material(
        color: selected ? context.tokens.primarySoft : Colors.transparent,
        child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              key: ValueKey('pick-folder-${folder.path}'),
              onTap: () => Navigator.pop(context, folder.path),
              child: Padding(
                padding: EdgeInsets.fromLTRB(16 + depth * 20.0, 4, 4, 4),
                child: Row(children: [
                  Icon(
                      folder.children.isEmpty
                          ? Icons.folder_rounded
                          : Icons.folder_copy_rounded,
                      size: 20,
                      color: context.tokens.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(folder.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodyLarge.copyWith(
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w500)),
                  ),
                  if (selected)
                    Icon(Icons.check_rounded, color: context.tokens.primary),
                  IconButton(
                    key: ValueKey('new-folder-in-${folder.path}'),
                    tooltip: "'${folder.name}' 안에 새 폴더",
                    onPressed: () => _create(folder),
                    icon: Icon(Icons.create_new_folder_outlined,
                        size: 20, color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
            )),
      ));
      for (final child in folder.children) {
        add(child, depth + 1);
      }
    }

    for (final root in _roots) {
      add(root, 0);
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(children: [
                Expanded(
                    child: Text('폴더 고르기', style: context.texts.titleLarge)),
                TextButton.icon(
                  key: const ValueKey('new-root-folder'),
                  onPressed: () => _create(null),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: const Text('새 폴더'),
                ),
              ]),
            ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Text('아직 폴더가 없어요. 새 폴더를 만들어 주세요.',
                    style: context.texts.bodyMedium
                        .copyWith(color: cs.onSurfaceVariant)),
              )
            else
              Flexible(child: ListView(shrinkWrap: true, children: rows)),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _NewFolderDialog extends StatefulWidget {
  const _NewFolderDialog({
    this.parentName,
    this.createsNow = false,
    this.initialName,
    this.renaming = false,
    this.taken = const [],
  });

  final String? parentName;
  final bool createsNow;
  final String? initialName;
  final bool renaming;
  final Iterable<String> taken;

  @override
  State<_NewFolderDialog> createState() => _NewFolderDialogState();
}

class _NewFolderDialogState extends State<_NewFolderDialog> {
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 누르기 전부터 띄우는 것은 '/' 하나뿐이다. 빈 칸에 빨간 글을 띄우면
  /// 아직 적지도 않았는데 혼나는 것처럼 보인다.
  String? get _error => _controller.text.contains('/') ? "'/'는 쓸 수 없어요" : null;

  /// 눌렀을 때 알려 줄 까닭.
  String? get _blockedReason => folderNameBlockedReason(
        _controller.text,
        renaming: widget.renaming,
        initialName: widget.initialName,
        taken: widget.taken,
      );

  /// 꺼진 단추를 눌렀을 때 적어 주는 까닭.
  String? _hint;

  void _submit() {
    final reason = _blockedReason;
    if (reason != null) {
      // 칸 아래에 빨간 오류('/')가 이미 떠 있으면 같은 말을 한 줄 더 적지
      // 않는다. 전에는 "'/'는 쓸 수 없어요" 밑에 "폴더 이름에 '/'는 쓸 수
      // 없어요."가 또 붙었다(안드로이드 점검 135).
      if (_error == null) setState(() => _hint = reason);
      return;
    }
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // 가로로 눕힌 폰에서 자판이 뜨면 칸이 다 안 들어간다(12-25).
      scrollable: true,
      title: Text(widget.renaming
          ? '폴더 이름 바꾸기'
          : widget.parentName == null
              ? '새 폴더'
              : "'${widget.parentName}' 안에 새 폴더"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('new-folder-name'),
            controller: _controller,
            autofocus: true,
            maxLength: 40,
            onChanged: (_) => setState(() => _hint = null),
            onSubmitted: (_) => _submit(),
            // 다른 칸과 같은 꼴로 둔다(5차 566, 사용자 요청). 테두리를
            // 걷고 면으로 그린다. 글자 수는 한도에 가까울 때만 적는다.
            buildCounter: nearLimitCounter,
            decoration: filledInputDecoration(
              context,
              label: '폴더 이름',
              // 글자 수 표시와 한 줄을 나눠 쓰므로 짧게. 까닭이 뜨면 비켜
              // 준다. 전에는 '첫 클립을 넣으면 생겨요' 밑에 "'trip' 폴더가 이미
              // 있어요."가 어긋난 자리에 겹겹이 붙었다(12-26).
              helper: widget.createsNow || widget.renaming || _hint != null
                  ? null
                  : '첫 클립을 넣으면 생겨요',
              showCounter: true,
            ).copyWith(errorText: _error),
          ),
          if (_hint case final hint?)
            Padding(
              // 칸 안의 글자와 왼쪽을 맞춘다.
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
              child: Text(
                hint,
                key: const ValueKey('folder-name-hint'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(
          key: const ValueKey('confirm-new-folder'),
          // 꺼져 있어도 눌리게 두고 까닭을 적는다(5차).
          onPressed: _submit,
          child: Text(widget.renaming ? '바꾸기' : '만들기'),
        ),
      ],
    );
  }
}
