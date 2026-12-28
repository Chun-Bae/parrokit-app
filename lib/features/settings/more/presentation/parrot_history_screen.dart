import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/calendar_date_label.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/features/settings/more/data/parrot_history.dart';

/// 패롯을 언제 무엇에 몇 개 썼는지, 어디서 받았는지.
///
/// 전에는 남은 수만 보여서, 9개가 6개가 된 까닭이나 만들다 실패한 것을
/// 돌려받았는지 알 길이 없었다(손님 눈 목록 37 '메2', 12-26).
class ParrotHistoryScreen extends StatefulWidget {
  const ParrotHistoryScreen({super.key, required this.uid, this.load});

  final String uid;

  /// 테스트에서 바꿔 끼운다.
  final Future<List<ParrotHistoryEntry>> Function(String uid)? load;

  @override
  State<ParrotHistoryScreen> createState() => _ParrotHistoryScreenState();
}

class _ParrotHistoryScreenState extends State<ParrotHistoryScreen> {
  List<ParrotHistoryEntry>? _entries;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final entries = await (widget.load ?? loadParrotHistory)(widget.uid);
      if (mounted) setState(() => _entries = entries);
    } catch (e) {
      AppLogger.w('[ParrotHistory] load failed', error: e);
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('패롯 기록'), centerTitle: true),
        body: SafeArea(child: _body(context)),
      );

  Widget _body(BuildContext context) {
    if (_error case final error?) {
      return SingleChildScrollView(
        child: LoadFailedState(
          offline: looksOffline(error),
          onRetry: () => unawaited(_load()),
        ),
      );
    }
    final entries = _entries;
    if (entries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries.isEmpty) {
      return const SingleChildScrollView(
        child: AppEmptyState(
          icon: Icons.receipt_long_rounded,
          title: '아직 기록이 없어요',
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, AppSpacing.xxl),
      itemCount: entries.length,
      itemBuilder: (context, index) => _EntryRow(
        entry: entries[index],
        showDay: index == 0 ||
            !DateUtils.isSameDay(entries[index - 1].at, entries[index].at),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.showDay});

  final ParrotHistoryEntry entry;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final count = NumberFormat.decimalPattern('ko').format(entry.amount.abs());
    final gained = entry.amount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDay)
          Padding(
            padding: const EdgeInsets.only(
                top: AppSpacing.lg, bottom: AppSpacing.xs),
            child: Text(
              parrotHistoryDay(entry.at, DateTime.now()),
              style: context.texts.labelMedium
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  // 시각은 이름 옆에 둔다. 아래 줄에 따로 있을 때는 한 화면에
                  // 열 줄밖에 안 들어왔다(12-29). 좁으면 아래로 내려간다.
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(entry.label,
                          style: context.texts.bodyLarge
                              .copyWith(color: cs.onSurface)),
                      Text(DateFormat('HH:mm').format(entry.at),
                          style: context.texts.bodySmall
                              .copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  gained ? '+$count' : '-$count',
                  // 화면을 읽어 주는 도구가 '-3'을 '3'으로 읽기도 한다.
                  semanticsLabel: gained ? '패롯 $count개 받음' : '패롯 $count개 빠짐',
                  style: context.texts.titleMedium.copyWith(
                    fontWeight: FontWeight.w700,
                    color: gained ? cs.primary : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 날짜 묶음의 이름. 올해가 아니면 해도 적는다.
String parrotHistoryDay(DateTime at, DateTime now) {
  if (DateUtils.isSameDay(at, now)) return '오늘';
  if (DateUtils.isSameDay(at, DateTime(now.year, now.month, now.day - 1))) {
    return '어제';
  }
  return calendarDateLabel(at, now);
}
