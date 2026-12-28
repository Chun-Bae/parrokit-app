// 단어 추가·단어 고치기에서 방금 지운 예문을 되돌리는 줄(12-29).
//
// 예문 칸의 ×는 묻지 않고 바로 지운다. 잘못 누르면 자동으로 받은 예문이
// 사라졌고, 다시 받으려면 오늘 몫이 또 줄었다. 묻는 창을 하나 더 두는 대신,
// 지운 그 자리에 되돌리는 줄을 둔다. 창 안이라 아래 알림은 창에 가린다.

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';

/// 지운 예문 하나. [source]는 이어진 문장의 id다(없으면 빈 글).
class RemovedExample {
  const RemovedExample({
    required this.index,
    required this.text,
    required this.meaning,
    this.source = '',
  });

  final int index;
  final String text;
  final String meaning;
  final String source;

  /// 적은 것이 없으면 되돌릴 것도 없다.
  bool get isBlank => text.trim().isEmpty && meaning.trim().isEmpty;

  /// 되돌릴 자리. 그새 예문이 줄었으면 맨 뒤다.
  int slotIn(int length) => index < length ? index : length;
}

/// 예문 칸들 [cards] 사이, 방금 지운 자리에 되돌리는 줄을 끼운다. 칸이 이미
/// [maxCount]개면 되돌릴 자리가 없으므로 두지 않는다.
List<Widget> withRemovedExampleRow(
  List<Widget> cards,
  RemovedExample? removed, {
  required int maxCount,
  required VoidCallback onUndo,
}) =>
    removed == null || cards.length >= maxCount
        ? cards
        : ([...cards]..insert(
            removed.slotIn(cards.length), RemovedExampleRow(onUndo: onUndo)));

class RemovedExampleRow extends StatelessWidget {
  const RemovedExampleRow({super.key, required this.onUndo});

  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Center(
          child: TextButton.icon(
            key: const ValueKey('undo-remove-example'),
            onPressed: onUndo,
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: const Text('지운 예문 되돌리기'),
          ),
        ),
      );
}
