import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:provider/provider.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/app_time_picker_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/leading_icon.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/reminder_sentence_picker.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 켜 뒀는데 휴대폰에서 이 앱 알림이 꺼져 있을 때 하는 말.
const String reminderBlockedHint = '휴대폰 알림이 꺼져 있어 오지 않아요';

/// 켜려는데 휴대폰이 이 앱 알림을 막아 못 켰을 때 하는 말.
const String reminderRefusedHint = '휴대폰 알림이 꺼져 있어 켤 수 없어요';

/// 휴대폰 알림을 허락받으러 가는 단추. 막힌 두 자리가 같은 이름을 쓴다.
const String reminderPhoneOnLabel = '알림 켜기';

/// 문장 없이 단어만 모으는 사람의 알림이 하는 일(손님 눈 목록 30 '투2').
const String reminderWordsHint = '단어를 복습하라고 알려 줘요';

/// 연습 알림을 켜 둔 채 휴대폰 알림이 꺼졌는지 본다.
///
/// 전에는 앱에 적힌 설정만 봐서, 휴대폰 설정에서 알림을 껐거나 백업으로 새
/// 폰에 옮겨 와 아직 허락하지 않았어도 '오후 10:48에 … 알려 줘요'라고 했다.
/// 알림은 영영 안 오는데 까닭을 알 수 없었다(안드로이드 점검 192번).
mixin _PhoneNotificationCheck<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  PracticeReminderSettings? _settings;

  /// 알림이 단어 복습을 부르는지. 그러면 문장을 고르는 두 줄을 두지 않는다.
  bool _words = false;
  bool _busy = false;
  bool _phoneBlocked = false;

  /// 방금 켜려 했는데 휴대폰이 막아 못 켰다.
  bool _refused = false;

  /// '알림 켜기'로 휴대폰 설정에 갔다. 거기서 켜고 돌아오면 연습 알림도 켠다.
  bool _turnOnWhenBack = false;

  /// 그 뒤로 정말 앱 밖에 나갔다. 허락을 묻는 창이 닫힐 때도 '돌아옴'이 오는데
  /// (나간 적은 없다) 그것을 설정에서 돌아온 것으로 세면 안 된다.
  bool _leftForPhone = false;

  /// 앱에서 연습 알림을 켜 뒀는지. 꺼 뒀으면 휴대폰에 묻지 않는다.
  bool get _reminderOn => _settings?.enabled ?? false;

  /// 켜려다 막혔을 때 그 자리에서 알리는 방법(줄은 알림 막대, 창은 창 안의 글).
  void _onRefused() {}

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 휴대폰 설정에서 켜거나 끄고 돌아오면 다시 본다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused) _leftForPhone = _turnOnWhenBack;
    if (state == AppLifecycleState.resumed) unawaited(_comeBack());
  }

  Future<void> _comeBack() async {
    if (_leftForPhone) {
      _leftForPhone = _turnOnWhenBack = false;
      if (await LocalNotificationService.notificationsEnabled() == true &&
          mounted &&
          !_busy &&
          !_reminderOn) {
        return _toggle(true);
      }
    }
    if (mounted) await _checkPhone();
  }

  Future<void> _checkPhone() async {
    final blocked = _reminderOn &&
        await LocalNotificationService.notificationsEnabled() == false;
    if (!mounted || blocked == _phoneBlocked) return;
    setState(() => _phoneBlocked = blocked);
  }

  Future<void> _toggle(bool on) async {
    final current = _settings;
    if (current == null) return;
    setState(() => _busy = true);
    final next =
        await applyReminderToggle(context: context, current: current, on: on);
    final words = await PracticeReminder.loadWords();
    if (!mounted) return;
    setState(() {
      _settings = next;
      _words = words;
      _busy = false;
      _refused = on && !next.enabled;
    });
    if (_refused) _onRefused();
    await _checkPhone();
  }

  /// 휴대폰 알림을 켜게 한다. 새 폰처럼 아직 묻지 않았으면 묻는 창이 뜨고,
  /// 이미 거절했으면 창 없이 거절로 끝나므로 휴대폰 설정 화면을 연다.
  ///
  /// 전에는 연습 알림을 켜 둔 사람에게만 이 길이 있었다. 거절한 사람이 나중에
  /// 켜려 하면 '휴대폰 설정에서 켜라'는 글만 떴고, 설정 창에서 켜면 그 글도 창
  /// 뒤에 가려 스위치가 말없이 도로 꺼졌다(손님 눈 목록 34 '미2', 12-26).
  Future<void> _turnOnPhone() async {
    setState(() => _busy = true);
    final allowed = await LocalNotificationService.requestPermission();
    if (!allowed) {
      _turnOnWhenBack = !_reminderOn;
      var opened = false;
      try {
        opened = await openAppNotificationSettings();
      } catch (_) {/* 못 열면 아래에서 어디로 가야 하는지 알린다 */}
      if (!opened) {
        _turnOnWhenBack = false;
        showToast('휴대폰 설정 > 패로킷 > 알림에서 켜 주세요.');
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (allowed && !_reminderOn) return _toggle(true);
    await _checkPhone();
  }
}

/// 더보기 > 앱의 '연습 알림' 줄. 켜면 정한 시각에 기기가 알려 준다.
/// 서버를 쓰지 않으므로 비용이 들지 않고 오프라인에서도 울린다.
///
/// 줄에는 지금 설정만 한 줄로 보여 주고, 누르면 설정 시트를 연다. 전에는
/// 옵션 네 줄이 더보기 목록 안에 그대로 펼쳐져 있어 지저분했다(5차, 사용자 의견).
class PracticeReminderTile extends StatefulWidget {
  const PracticeReminderTile({super.key});

  @override
  State<PracticeReminderTile> createState() => _PracticeReminderTileState();
}

class _PracticeReminderTileState extends State<PracticeReminderTile>
    with WidgetsBindingObserver, _PhoneNotificationCheck {
  @override
  void _onRefused() => showActionToast(
        ScaffoldMessenger.of(context),
        '$reminderRefusedHint.',
        label: reminderPhoneOnLabel,
        onPressed: () {
          if (mounted && !_busy) unawaited(_turnOnPhone());
        },
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await PracticeReminder.load();
    final words = await PracticeReminder.loadWords();
    if (!mounted) return;
    setState(() {
      _settings = loaded;
      _words = words;
    });
    await _checkPhone();
  }

  Future<void> _openSettings() async {
    final settings = _settings;
    if (settings == null) return;
    await showAppSheet<void>(
      context: context,
      fullHeight: false,
      builder: (context) => const PracticeReminderSheet(),
    );
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final cs = Theme.of(context).colorScheme;
    final blocked = _reminderOn && _phoneBlocked;
    // 이름 아래 한 줄. 켜져 있을 때(언제 울리는지)와 막혔을 때(까닭)만 적는다.
    // 꺼져 있을 때는 '정한 시각에 따라 말할 문장을 알려 줘요'라고 적었는데,
    // 이름만으로 읽혀서 뺐다(군더더기 덜기, 12-28). 읽는 중에도 적지 않는다 -
    // 꺼 둔 사람은 줄 높이가 잠깐 바뀌는 것을 보게 된다.
    final String? sub = settings == null
        ? null
        : blocked
            ? reminderBlockedHint
            : settings.enabled
                // 언제 오는지만 적는다. 어떤 문장을 어떤 차례로 알리는지까지
                // 적으니 두 줄이 됐고, 그것은 창 안의 칸에 있다(12-29).
                ? settings.whenLabelFor(
                    use24: MediaQuery.alwaysUse24HourFormatOf(context))
                : null;
    // 같은 '앱' 칸의 테마·새 클립 화면 줄과 똑같이 그린다. 예전에는 이 줄만
    // ListTile이라 아이콘과 글자가 오른쪽으로 더 들어가 있었다(5차).
    return Semantics(
        button: true,
        child: InkWell(
          key: const ValueKey('practice-reminder-tile'),
          onTap: settings == null || _busy ? null : _openSettings,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                const LeadingIcon(icon: Icons.alarm_rounded),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('연습 알림',
                          style: context.texts.bodyLarge
                              .copyWith(fontWeight: FontWeight.w700)),
                      if (sub != null)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: Text(
                            sub,
                            style: context.texts.bodySmall.copyWith(
                                color: blocked
                                    ? cs.error
                                    : cs.onSurface.withValues(alpha: 0.6)),
                          ),
                        ),
                    ],
                  ),
                ),
                // 이름 없는 스위치라 화면 읽기가 '꺼짐, 전환'이라고만 읽었다(손님 눈
                // 목록 4 '처').
                Semantics(
                  label: '연습 알림',
                  child: Switch(
                    key: const ValueKey('practice-reminder-switch'),
                    value: settings?.enabled ?? false,
                    onChanged: settings == null || _busy ? null : _toggle,
                  ),
                ),
              ],
            ),
          ),
        ));
  }
}

/// 알림을 켜고 끈다. 켤 때는 휴대폰 알림 권한을 묻고, 거절하면 켜지 않는다.
/// 바뀐 설정을 돌려준다. 켜려 했는데 꺼진 채로 돌아오면 휴대폰이 막은 것이다.
Future<PracticeReminderSettings> applyReminderToggle({
  required BuildContext context,
  required PracticeReminderSettings current,
  required bool on,
}) async {
  final accountId =
      context.read<UserProvider>().currentUser?.id ?? guestAccountId;
  if (!on) {
    final next = current.copyWith(enabled: false);
    await PracticeReminder.save(next);
    await applyPracticeReminder(
        settings: next, candidates: const [], accountId: accountId);
    return next;
  }
  final allowed = await LocalNotificationService.requestPermission();
  if (!allowed) return current;
  final next = current.copyWith(enabled: true);
  await PracticeReminder.save(next);
  await applyPracticeReminder(
      settings: next,
      candidates: await reminderCandidates(accountId),
      accountId: accountId);
  return next;
}

/// 알림에 띄울 문장 후보. 못 읽어도 알림은 기본 문구로 울린다.
Future<List<ReminderCandidate>> reminderCandidates(String accountId) async {
  try {
    final mine = await MySentenceStore.load(accountId);
    return reminderCandidatesFor(accountId, mine);
  } catch (_) {
    return const [];
  }
}

/// 연습 알림 설정 시트. 더보기 줄을 누르면 열린다.
class PracticeReminderSheet extends StatefulWidget {
  const PracticeReminderSheet({super.key});

  @override
  State<PracticeReminderSheet> createState() => _PracticeReminderSheetState();
}

class _PracticeReminderSheetState extends State<PracticeReminderSheet>
    with WidgetsBindingObserver, _PhoneNotificationCheck {
  Set<String> _chosen = const {};

  /// 고른 끝 시각을 못 쓸 때 스위치 아래에 띄우는 말. 알림 막대는 이 창 뒤에
  /// 가려서 안 보인다.
  String? _endProblem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await PracticeReminder.load();
    var chosen = await PracticeReminder.loadChosen();
    final words = await PracticeReminder.loadWords();
    if (!mounted) return;
    if (chosen.isNotEmpty) {
      try {
        // 이 계정에 있는 문장만 센다. 앞에 쓰던 계정의 것이나 지운 문장은 알림에
        // 안 나오는데 '고른 3개'로 셌다.
        final mine = await MySentenceStore.load(_accountId);
        chosen = chosen.intersection({for (final s in mine) s.id});
      } catch (_) {/* 못 읽으면 적어 둔 대로 둔다 */}
      if (!mounted) return;
    }
    setState(() {
      _settings = loaded;
      _chosen = chosen;
      _words = words;
    });
    await _checkPhone();
  }

  String get _accountId =>
      context.read<UserProvider>().currentUser?.id ?? guestAccountId;

  Future<void> _apply(PracticeReminderSettings next) async {
    final accountId = _accountId;
    setState(() {
      _settings = next;
      _endProblem = null;
      _busy = true;
    });
    await PracticeReminder.save(next);
    final candidates = next.enabled
        ? await reminderCandidates(accountId)
        : const <ReminderCandidate>[];
    await applyPracticeReminder(
        settings: next, candidates: candidates, accountId: accountId);
    final words = await PracticeReminder.loadWords();
    if (!mounted) return;
    setState(() {
      _words = words;
      _busy = false;
    });
  }

  Future<void> _pickTime() async {
    final current = _settings;
    if (current == null) return;
    final picked = await showAppTimePickerSheet(
      context: context,
      initial: TimeOfDay(hour: current.hour, minute: current.minute),
      title: current.repeats ? '알림을 받기 시작할 시각' : '알림 받을 시각',
    );
    if (!mounted || picked == null) return;
    await _apply(current
        .copyWith(hour: picked.hour, minute: picked.minute)
        .withRoomToRepeat);
  }

  Future<void> _pickInterval(int minutes) async {
    final current = _settings;
    if (current == null || minutes == current.intervalMinutes) return;
    await _apply(current.copyWith(intervalMinutes: minutes).withRoomToRepeat);
  }

  /// 간격으로 받을 때 그날 그만 받을 시각.
  Future<void> _pickEndHour() async {
    final current = _settings;
    if (current == null) return;
    final picked = await showAppTimePickerSheet(
      context: context,
      initial: TimeOfDay(hour: current.endHour, minute: current.endMinute),
      title: '알림을 그만 받을 시각',
    );
    if (!mounted || picked == null) return;
    final next =
        current.copyWith(endHour: picked.hour, endMinute: picked.minute);
    if (!next.endsAfterStart) {
      setState(() => _endProblem = '${current.label}보다 늦은 시각을 골라 주세요.');
      return;
    }
    await _apply(next);
  }

  /// 알림에 쓸 문장 고르기.
  Future<void> _pickSentences() async {
    setState(() => _busy = true);
    List<DefaultConversationSentence> sentences = const [];
    try {
      sentences = await MySentenceStore.load(_accountId);
    } catch (_) {
      // 못 읽으면 빈 목록으로 연다(창이 그 사정을 알린다).
    }
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    final picked = await showReminderSentencePicker(
      context: context,
      sentences: sentences,
      chosen: _chosen,
    );
    if (!mounted || picked == null) return;
    setState(() => _chosen = picked);
    await PracticeReminder.saveChosen(picked);
    final current = _settings;
    // 고른 문장이 바로 반영되게 다시 예약한다.
    if (current != null && current.enabled) await _apply(current);
  }

  Future<void> _pickMode(ReminderPick pick) async {
    final current = _settings;
    if (current == null || pick == current.pick) return;
    await _apply(current.copyWith(pick: pick));
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final cs = Theme.of(context).colorScheme;
    if (settings == null) {
      return const SizedBox(
          height: 160, child: Center(child: CircularProgressIndicator()));
    }
    return SafeArea(
      top: false,
      // 시트는 화면 높이의 9/16까지다. 낮은 화면이나 큰 글자에서는 다 안 들어가
      // 아래가 잘렸다.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('연습 알림',
                      style: context.texts.titleLarge
                          .copyWith(fontWeight: FontWeight.w800)),
                ),
                Semantics(
                  label: '연습 알림',
                  child: Switch(
                    key: const ValueKey('practice-reminder-sheet-switch'),
                    value: settings.enabled,
                    onChanged: _busy ? null : _toggle,
                  ),
                ),
              ],
            ),
            if (settings.enabled ? _phoneBlocked : _refused)
              Row(children: [
                Expanded(
                  child: Text(
                      settings.enabled
                          ? reminderBlockedHint
                          : reminderRefusedHint,
                      style: context.texts.bodySmall.copyWith(color: cs.error)),
                ),
                TextButton(
                  key: const ValueKey('practice-reminder-phone-on'),
                  onPressed: _busy ? null : _turnOnPhone,
                  child: const Text(reminderPhoneOnLabel),
                ),
              ])
            // 꺼져 있을 때는 '켜면 정한 때에 따라 말할 문장을 알려 줘요'라고
            // 적었다. 이름과 아래 네 칸이 하는 말이라 뺐다(군더더기 덜기, 12-28).
            // 켜져 있을 때의 '오전 9:00~오후 10:00, 3시간마다 …'도 아래 칸을
            // 그대로 옮긴 말이라 뺐다(12-29). 단어만 모으는 사람에게는 무엇을
            // 알리는지 적은 칸이 없어 한 줄을 둔다.
            else if (settings.enabled && (_endProblem != null || _words))
              Text(
                _endProblem ?? reminderWordsHint,
                style: context.texts.bodySmall.copyWith(
                    color:
                        _endProblem != null ? cs.error : cs.onSurfaceVariant),
              ),
            const SizedBox(height: 12),
            Opacity(
              opacity: settings.enabled ? 1 : 0.45,
              child: IgnorePointer(
                ignoring: !settings.enabled,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(
                    children: [
                      _ReminderOptionRow(
                        label: settings.repeats ? '받는 때' : '받는 시각',
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          _ReminderValue(
                            valueKey: const ValueKey('practice-reminder-time'),
                            text: settings.labelFor(
                                use24: MediaQuery.alwaysUse24HourFormatOf(
                                    context)),
                            onTap: _busy ? null : _pickTime,
                          ),
                          if (settings.repeats) ...[
                            Text(' ~ ',
                                style: context.texts.bodyMedium
                                    .copyWith(color: cs.onSurfaceVariant)),
                            _ReminderValue(
                              valueKey: const ValueKey('practice-reminder-end'),
                              text: settings.endLabelFor(
                                  use24: MediaQuery.alwaysUse24HourFormatOf(
                                      context)),
                              onTap: _busy ? null : _pickEndHour,
                            ),
                          ],
                        ]),
                      ),
                      _ReminderOptionRow(
                        label: '얼마나 자주',
                        last: _words,
                        child: PopupMenuButton<int>(
                          key: const ValueKey('practice-reminder-interval'),
                          enabled: !_busy,
                          initialValue: settings.intervalMinutes,
                          tooltip: '알림 간격',
                          onSelected: _pickInterval,
                          itemBuilder: (context) => [
                            for (final minutes in reminderIntervalChoices)
                              PopupMenuItem<int>(
                                value: minutes,
                                child: Text(reminderIntervalLabel(minutes)),
                              ),
                          ],
                          child: _ReminderValue(
                            text:
                                reminderIntervalLabel(settings.intervalMinutes),
                            trailingArrow: true,
                          ),
                        ),
                      ),
                      if (!_words) ...[
                        _ReminderOptionRow(
                          label: '어떤 문장',
                          child: _ReminderValue(
                            valueKey:
                                const ValueKey('practice-reminder-sentences'),
                            text: _chosen.isEmpty
                                ? '내 문장 전부'
                                : '고른 ${_chosen.length}개',
                            onTap: _busy ? null : _pickSentences,
                          ),
                        ),
                        _ReminderOptionRow(
                          label: '어떤 차례로',
                          last: true,
                          child: PopupMenuButton<ReminderPick>(
                            key: const ValueKey('practice-reminder-pick'),
                            enabled: !_busy,
                            initialValue: settings.pick,
                            tooltip: '문장 고르는 방식',
                            onSelected: _pickMode,
                            itemBuilder: (context) => [
                              for (final pick in ReminderPick.values)
                                PopupMenuItem<ReminderPick>(
                                  value: pick,
                                  child: Text(pick.label),
                                ),
                            ],
                            child: _ReminderValue(
                              text: settings.pick.label,
                              trailingArrow: true,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('practice-reminder-done'),
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
                child: const Text('닫기'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 연습 알림 설정 한 줄: 왼쪽에 이름, 오른쪽에 지금 값.
class _ReminderOptionRow extends StatelessWidget {
  const _ReminderOptionRow({
    required this.label,
    required this.child,
    this.last = false,
  });

  final String label;
  final Widget child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.4)))),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: context.texts.bodyMedium
                    .copyWith(color: cs.onSurfaceVariant)),
          ),
          child,
        ],
      ),
    );
  }
}

/// 오른쪽에 놓이는 값. 누를 수 있으면 알약으로 보인다.
class _ReminderValue extends StatelessWidget {
  const _ReminderValue({
    required this.text,
    this.onTap,
    this.trailingArrow = false,
    this.valueKey,
  });

  final String text;
  final VoidCallback? onTap;
  final bool trailingArrow;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final content = Semantics(
        button: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(text,
                style: context.texts.bodyMedium.copyWith(
                    color: context.tokens.primary,
                    fontWeight: FontWeight.w700)),
            if (trailingArrow)
              Icon(Icons.keyboard_arrow_down,
                  size: 18, color: context.tokens.primary),
          ]),
        ));
    if (onTap == null) return content;
    return Semantics(
        button: true,
        child: InkWell(
          key: valueKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.full),
          child: content,
        ));
  }
}
