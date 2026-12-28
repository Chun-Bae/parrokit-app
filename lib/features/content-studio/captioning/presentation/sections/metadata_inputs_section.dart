import 'package:flutter/material.dart';
import '../../data/constants/edit_strings.dart';
import '../providers/captioning_provider.dart';
import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/features/collection/library/presentation/folder_picker_sheet.dart';
import 'package:parrokit/features/collection/library/presentation/folder_tree.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

class MetadataInputsSection extends StatelessWidget {
  const MetadataInputsSection({super.key, required this.vm});

  final CaptioningProvider vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 폴더. 예전엔 이름을 직접 치는 칸이라 폴더 안의 폴더에 넣으려면
          // '/'를 쳐야 했다. 이제 눌러서 트리에서 고르고, 새 폴더도 거기서 만든다.
          _FolderField(vm: vm),

          Divider(height: 1, color: context.tokens.dividerSubtle),

          // 2. 클립 제목
          _LinearInputField(
            label: EditStrings.clipTitleLabel,
            hint: EditStrings.clipTitleHint,
            controller: vm.titleCtl,
          ),

          Divider(height: 1, color: context.tokens.dividerSubtle),

          // 3. 태그
          _LinearInputField(
            label: EditStrings.tagsLabel,
            hint: EditStrings.tagsHint,
            controller: vm.tagsCtl,
            // 적은 것이 있을 때만 '추가'가 나온다. 전에는 빈 칸 옆에 흐려진 채
            // 늘 있었다(12-29).
            trailing: ValueListenableBuilder<TextEditingValue>(
              valueListenable: vm.tagsCtl,
              builder: (context, value, _) => value.text.trim().isEmpty
                  // 줄 높이는 그대로 둔다. 적기 시작할 때 아래가 밀리지 않는다.
                  ? const SizedBox(height: kMinInteractiveDimension)
                  : TextButton(
                      key: const ValueKey('caption-add-tag'),
                      onPressed: () => _submitTag(vm),
                      child: const Text('추가'),
                    ),
            ),
            onSubmitted: (_) => _submitTag(vm),
            whileFocused: _UsedTags(vm: vm),
          ),

          if (vm.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: -8,
              children: vm.tags
                  .map((tag) => Chip(
                        label: Text(tagLabel(tag),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: theme.colorScheme.onSurface)),
                        deleteIcon: const Icon(Icons.close_rounded, size: 16),
                        deleteButtonTooltipMessage: '$tag 태그 빼기',
                        padding: const EdgeInsets.all(0),
                        onDeleted: () => vm.removeTag(tag),
                        backgroundColor: context.tokens.surfaceContainerHigh,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// 칸에 적은 태그를 더한다. 이미 있는 태그면 까닭을 말한다(5차 361).
void _submitTag(CaptioningProvider vm) {
  final typed = typedTags(vm.tagsCtl.text);
  var added = false;
  for (final tag in typed) {
    if (vm.addTag(tag)) added = true;
  }
  vm.tagsCtl.clear();
  if (typed.isNotEmpty && !added) showToast(EditStrings.duplicateTagMessage);
}

/// 다른 클립에 붙여 둔 태그. 태그 칸을 누르면 칸 아래에 떠서 눌러 붙인다. 적기
/// 시작하면 그 글이 든 것만 남는다. 전에는 같은 태그도 클립마다 다시 적어야 했고,
/// 조금 다르게 적으면 태그가 둘로 갈렸다(12-29).
class _UsedTags extends StatelessWidget {
  const _UsedTags({required this.vm});

  final CaptioningProvider vm;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: vm.tagsCtl,
        builder: (context, value, _) {
          final typed = tagKey(value.text.trim());
          final names = [
            for (final name in vm.usedTagNames)
              if (!hasTag(vm.tags, name) && tagKey(name).contains(typed)) name
          ];
          if (names.isEmpty) return const SizedBox.shrink();
          return SingleChildScrollView(
            key: const ValueKey('caption-used-tags'),
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 6, children: [
              for (final name in names.take(20))
                ActionChip(
                  key: ValueKey('use-tag-$name'),
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: Text(tagLabel(name)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    vm.addTag(name);
                    vm.tagsCtl.clear();
                  },
                ),
            ]),
          );
        },
      );
}

/// 칸이 좁으면 자르지 않고 줄여서 한 줄에 다 보이는 안내 글.
///
/// 너비 320dp에 큰 글씨(1.3배)면 안내 글이 '눌러서 폴더 고…', '클립 제목을 적어
/// 주…', '태그를 적…'으로 잘렸다(손님 눈 목록 15 '히', 12-24 에뮬레이터). 넓으면
/// 제 크기 그대로다.
class _FittedHint extends StatelessWidget {
  const _FittedHint(this.text, {required this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // 줄 높이와 기준선은 줄이지 않은 글자 것을 쓴다. 줄인 글만 두면 칸이 그만큼
      // 낮아져, 적은 글과 높이가 어긋난다.
      ExcludeSemantics(child: Text(' ', style: style, maxLines: 1)),
      Positioned.fill(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(text, style: style, maxLines: 1, softWrap: false),
        ),
      ),
    ]);
  }
}

/// 칸 이름의 너비. 세 줄이 나란하도록 같은 값을 쓴다. 글씨를 키우면 같이
/// 넓힌다 - 70에 묶여 있어 '클립 제 / 목 *'으로 끊겼다.
double _labelWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) / 14 * 70;

class _LinearInputField extends StatefulWidget {
  const _LinearInputField({
    required this.label,
    required this.hint,
    required this.controller,
    this.onSubmitted,
    this.trailing,
    this.whileFocused,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;

  /// 칸에 커서가 있는 동안만 칸 아래에 보인다.
  final Widget? whileFocused;

  @override
  State<_LinearInputField> createState() => _LinearInputFieldState();
}

class _LinearInputFieldState extends State<_LinearInputField> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: _labelWidth(context),
            child: Text(
              widget.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              onTapOutside: (_) => _focusNode.unfocus(),
              onSubmitted: widget.onSubmitted,
              // 태그는 이어서 여러 개를 적는다. 하나 넣을 때마다 자판이 닫혀
              // 칸을 다시 눌러야 했다(손님 눈 목록 39 '라3'). 빈 칸에서 완료를
              // 누르면 닫힌다.
              onEditingComplete: widget.onSubmitted == null
                  ? null
                  : () {
                      if (widget.controller.text.trim().isEmpty) {
                        _focusNode.unfocus();
                      }
                      widget.controller.clearComposing();
                    },
              // 넣은 태그가 자판에 가리지 않게 칸 아래를 비워 둔다.
              scrollPadding: widget.onSubmitted == null
                  ? const EdgeInsets.all(20)
                  : const EdgeInsets.fromLTRB(20, 20, 20, 140),
              // 폴더 칸의 고른 값과 같게 적는다. 흐리면 안내 글처럼 보인다.
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600, color: cs.onSurface),
              decoration: InputDecoration(
                hint: _FittedHint(
                  widget.hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.35),
                  ),
                ),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                filled: false,
                // 포커싱이 안될 땐 투명하게 안보이게 (InputBorder.none)
                // 포커싱 될 때만 primary color 밑줄 적용
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: cs.primary, width: 1.5),
                ),
              ),
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 8),
            // 이 단추를 눌러도 칸 밖을 누른 것이 아니다(자판을 안 닫는다).
            TextFieldTapRegion(child: widget.trailing!),
          ],
        ],
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row,
      if (_focusNode.hasFocus && widget.whileFocused != null)
        TextFieldTapRegion(child: widget.whileFocused!),
    ]);
  }
}

/// 폴더 칸. 고른 폴더와 그 위의 길을 보여주고, 누르면 폴더 고르기를 연다.
class _FolderField extends StatelessWidget {
  const _FolderField({required this.vm});

  final CaptioningProvider vm;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: vm.collectionNameCtl,
      builder: (context, value, _) {
        final path = normalizeFolderPath(value.text);
        final names = path.split('/');
        return InkWell(
          key: const ValueKey('caption-folder-field'),
          onTap: () async {
            // 범위가 아니라 글칸의 초점을 놓는다. 범위만 놓으면 창이 닫힐 때 적던
            // 칸으로 돌아가 자판이 다시 올라왔다.
            FocusManager.instance.primaryFocus?.unfocus();
            final picked = await showFolderPicker(
              context,
              existingNames: vm.allCollectionNames,
              selected: path.isEmpty ? null : path,
            );
            if (picked != null) vm.collectionNameCtl.text = picked;
          },
          child: Semantics(
              button: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(children: [
                  SizedBox(
                    width: _labelWidth(context),
                    child: Text(EditStrings.collectionLabel,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant)),
                  ),
                  Icon(Icons.folder_rounded,
                      size: 18,
                      color:
                          path.isEmpty ? cs.outline : context.tokens.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    // 안내 글은 자르지 않고 줄인다. 폴더 안의 폴더면 고른 폴더를 크게,
                    // 그 위의 길은 아래에 작게 적는다. 한 줄로 이으면 끝이 잘려 정작
                    // 고른 폴더 이름이 안 보였다(12-26 에뮬레이터).
                    child: path.isEmpty
                        ? _FittedHint(
                            EditStrings.collectionHint,
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(color: cs.outline),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                names.last,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(color: cs.onSurface),
                              ),
                              if (names.length > 1)
                                Text(
                                  names.take(names.length - 1).join(' › '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                            ],
                          ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                ]),
              )),
        );
      },
    );
  }
}
