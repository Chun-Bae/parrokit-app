// 자동 자막을 만들기 전에 묻는 시트(정리 잡 반복 355).
//
// 패롯이 드는 일을 시작하는 자리인데 110줄이 한 줄도 돌지 않았다. 틀리면
// - 값이 안 적히거나 틀린 채로 시작한다
// - 취소했는데 시작한다(패롯이 깎인다)
// - 다 됐는데 시트가 안 닫히거나, 엉뚱한 화면이 닫힌다
//
// 실행: flutter test test/features/content-studio/captioning/stt_confirm_dialog_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/asr_engine.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/stt_confirm_dialog.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/stt_progress_card.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.coins);

  @override
  final int coins;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 자막 만들기를 적어만 두는 가짜. 도는 상태는 진짜와 같은 규칙으로 본다.
class _Vm extends ChangeNotifier implements CaptioningProvider {
  _Vm({int coins = 100, this.duration}) : userProvider = _User(coins);

  @override
  final UserProvider userProvider;

  final int? duration;

  @override
  int? get videoDurationMs => duration;

  SttProcessState _state = SttProcessState.idle;

  @override
  SttProcessState get sttState => _state;

  @override
  bool get isSttProcessing =>
      _state != SttProcessState.idle &&
      _state != SttProcessState.done &&
      _state != SttProcessState.error;

  int _progress = 0;
  int _total = 0;

  @override
  int get sttProgress => _progress;

  @override
  int get sttTotal => _total;

  void set(SttProcessState state, {int progress = 0, int total = 0}) {
    _state = state;
    _progress = progress;
    _total = total;
    notifyListeners();
  }

  @override
  int writtenSegments = 0;

  final started = <AsrEngine>[];

  /// 채워 두면 자막 만들기가 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  @override
  Future<void> startStt(AsrEngine engine) async {
    started.add(engine);
    set(SttProcessState.extracting);
    await gate?.future;
    set(SttProcessState.done);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  /// 앞 화면 → 편집 화면 → 시트. 어느 화면이 닫히는지 가리려고 두 겹으로 둔다.
  Future<void> open(WidgetTester tester, _Vm vm) async {
    tester.view.physicalSize = const Size(440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: TextButton(
                        onPressed: () => showSttConfirmDialog(context, vm: vm),
                        child: const Text('편집 화면'),
                      ),
                    ),
                  ),
                ),
              )),
              child: const Text('앞 화면'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('앞 화면'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편집 화면'));
    // 도는 표시가 끝없이 돌 수 있어 settle 대신 넉넉히 넘긴다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// 시트 전환(300ms)과 닫히는 움직임을 넘긴다.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder startButton() => find.widgetWithText(FilledButton, '시작');
  Finder cancelButton() => find.widgetWithText(TextButton, '취소');
  String costLine(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('stt-cost-line'))).data!;

  group('시작하기 전에 보이는 것', () {
    testWidgets('적어 둔 구간이 있으면 바뀐다고 알린다', (tester) async {
      const line = '적어 둔 구간 3개가 새 자막으로 바뀌어요.';
      await open(tester, _Vm(duration: 12000)..writtenSegments = 3);
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('무엇을 하는지와 고를 엔진, 두 단추가 있다', (tester) async {
      await open(tester, _Vm());

      expect(find.text(EditStrings.sttConfirmTitle), findsOneWidget);
      expect(find.text('영상 소리를 듣고 자막 초안을 만들어요.'), findsOneWidget);
      expect(find.text(AsrEngine.whisper.label), findsOneWidget);
      expect(find.text(AsrEngine.whisper.description), findsOneWidget);
      // 하나뿐인 엔진이 골라져 있다.
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(startButton(), findsOneWidget);
      expect(cancelButton(), findsOneWidget);
      expect(find.byType(SttProgressCard), findsNothing);
    });

    testWidgets('영상 길이를 알면 이 영상에 드는 패롯을 적는다', (tester) async {
      // 25초 → 10초에 1패롯, 올림 → 3패롯.
      await open(tester, _Vm(duration: 25000));
      expect(costLine(tester), '이 영상은 3패롯 들어요 · 10초에 1패롯');
    });

    testWidgets('영상 길이를 모르면 단가만 적는다', (tester) async {
      await open(tester, _Vm());
      expect(costLine(tester), '10초에 1패롯 들어요');
    });

    testWidgets('패롯이 모자라면 누르기 전에 알린다', (tester) async {
      await open(tester, _Vm(duration: 25000, coins: 2));

      expect(find.byKey(const ValueKey('stt-short-line')), findsOneWidget);
      expect(find.text('지금 패롯이 2개예요. 1개가 더 있어야 해요.'), findsOneWidget);
    });

    testWidgets('패롯이 딱 맞으면 모자란다고 하지 않는다', (tester) async {
      await open(tester, _Vm(duration: 25000, coins: 3));
      expect(find.byKey(const ValueKey('stt-short-line')), findsNothing);
    });

    testWidgets('길이를 모르면 패롯이 0개여도 모자란다고 하지 않는다', (tester) async {
      await open(tester, _Vm(coins: 0));
      expect(find.byKey(const ValueKey('stt-short-line')), findsNothing);
    });
  });

  testWidgets('취소를 누르면 시작하지 않고 시트만 닫는다', (tester) async {
    final vm = _Vm(duration: 25000);
    await open(tester, vm);
    await tester.tap(cancelButton());
    await wait(tester);

    expect(vm.started, isEmpty);
    expect(find.text(EditStrings.sttConfirmTitle), findsNothing);
    expect(find.text('편집 화면'), findsOneWidget);
  });

  group('시작을 누르면', () {
    testWidgets('고른 엔진으로 한 번 시작하고 진행 화면으로 바뀐다', (tester) async {
      final vm = _Vm(duration: 25000)..gate = Completer<void>();
      await open(tester, vm);
      await tester.tap(startButton());
      await wait(tester);

      expect(vm.started, [AsrEngine.whisper]);
      // 시트 제목과 카드 머리말이 같은 말이라 둘이 보인다.
      expect(find.byKey(const ValueKey('progress')), findsOneWidget);
      expect(find.text(EditStrings.sttRunningLabel), findsWidgets);
      expect(find.byType(SttProgressCard), findsOneWidget);
      // 도는 동안에는 다시 시작하거나 취소할 단추가 없다.
      expect(startButton(), findsNothing);
      expect(cancelButton(), findsNothing);
      expect(find.byKey(const ValueKey('stt-cost-line')), findsNothing);
    });

    testWidgets('진행 수치를 그대로 보여 준다', (tester) async {
      final vm = _Vm(duration: 25000)..gate = Completer<void>();
      await open(tester, vm);
      await tester.tap(startButton());
      await wait(tester);

      vm.set(SttProcessState.translating, progress: 2, total: 5);
      await tester.pump();
      expect(find.text('번역 중 (2/5)'), findsOneWidget);
    });

    testWidgets('다 되면 시트만 닫고 편집 화면은 그대로 둔다', (tester) async {
      final vm = _Vm(duration: 25000)..gate = Completer<void>();
      await open(tester, vm);
      await tester.tap(startButton());
      await wait(tester);

      vm.gate!.complete();
      await wait(tester);

      expect(find.text(EditStrings.sttRunningLabel), findsNothing);
      expect(find.text(EditStrings.sttConfirmTitle), findsNothing);
      expect(find.text('편집 화면'), findsOneWidget);
      expect(vm.started, hasLength(1));
    });
  });

  testWidgets('이미 도는 중에 열면 묻지 않고 진행 화면부터 보인다', (tester) async {
    final vm = _Vm(duration: 25000)..set(SttProcessState.transcribing);
    await open(tester, vm);

    expect(find.byKey(const ValueKey('progress')), findsOneWidget);
    expect(find.text(EditStrings.sttRunningLabel), findsWidgets);
    expect(find.byType(SttProgressCard), findsOneWidget);
    expect(startButton(), findsNothing);
    expect(find.byKey(const ValueKey('stt-cost-line')), findsNothing);
    expect(vm.started, isEmpty);
  });

  // 긴 영상은 몇 분이 걸린다. 그 사이 시트를 내려 닫을 수 있다(막지 않는다).
  // 전에는 끝날 때 '맨 위 화면'을 닫아 편집 화면이 닫혔다(반복 355에서 찾음,
  // 2026-12-03 고침). 이제 시트가 떠 있을 때만 시트를 닫는다.
  testWidgets('도는 사이에 시트를 닫아도, 끝날 때 편집 화면은 그대로다', (tester) async {
    final vm = _Vm(duration: 25000)..gate = Completer<void>();
    await open(tester, vm);
    await tester.tap(startButton());
    await wait(tester);

    // 시트 바깥(위쪽)을 눌러 닫는다.
    await tester.tapAt(const Offset(220, 40));
    await wait(tester);
    expect(find.byType(SttProgressCard), findsNothing,
        reason: '도는 동안에도 시트는 닫힌다');
    expect(find.text('편집 화면'), findsOneWidget);

    vm.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('편집 화면'), findsOneWidget);
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isTrue,
        reason: '앞 화면 위에 편집 화면이 남아 있다');
  });

  // 닫았다 다시 연 창이 끝난 뒤 '시작'을 또 물었다. 누르면 패롯이 두 번 든다
  // (손님 눈 목록 36 '피2', 12-26).
  testWidgets('도는 사이에 다시 연 창은 끝나면 닫히고 다시 묻지 않는다', (tester) async {
    final vm = _Vm(duration: 25000)..gate = Completer<void>();
    await open(tester, vm);
    await tester.tap(startButton());
    await wait(tester);
    await tester.tapAt(const Offset(220, 40));
    await tester.pumpAndSettle();

    unawaited(showSttConfirmDialog(tester.element(find.text('편집 화면')), vm: vm));
    await wait(tester);
    expect(find.byType(SttProgressCard), findsOneWidget);

    vm.gate!.complete();
    await tester.pumpAndSettle();

    expect(startButton(), findsNothing);
    expect(find.text(EditStrings.sttConfirmTitle), findsNothing);
    expect(find.text('편집 화면'), findsOneWidget);
    expect(vm.started, hasLength(1));
  });

  testWidgets('시트가 내려가는 중에 끝나도 편집 화면은 그대로다', (tester) async {
    final vm = _Vm(duration: 25000)..gate = Completer<void>();
    await open(tester, vm);
    await tester.tap(startButton());
    await wait(tester);

    await tester.tapAt(const Offset(220, 40));
    await tester.pump(const Duration(milliseconds: 50));
    vm.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(SttProgressCard), findsNothing);
    expect(find.text('편집 화면'), findsOneWidget);
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isTrue,
        reason: '앞 화면 위에 편집 화면이 남아 있다');
  });

  testWidgets('끝날 때 위에 다른 창이 떠 있으면 그 창은 두고 시트만 닫는다', (tester) async {
    final vm = _Vm(duration: 25000)..gate = Completer<void>();
    await open(tester, vm);
    await tester.tap(startButton());
    await wait(tester);

    unawaited(showDialog<void>(
      context: tester.element(find.byType(SttProgressCard)),
      builder: (_) => const AlertDialog(content: Text('패롯이 모자라요')),
    ));
    await wait(tester);
    vm.gate!.complete();
    await wait(tester);

    expect(find.text('패롯이 모자라요'), findsOneWidget);
    expect(find.byType(SttProgressCard), findsNothing);
    expect(startButton(), findsNothing);
  });

  testWidgets('편집 화면까지 사라진 뒤에 끝나면 아무것도 닫지 않는다', (tester) async {
    final vm = _Vm(duration: 25000)..gate = Completer<void>();
    await open(tester, vm);
    await tester.tap(startButton());
    await wait(tester);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator
      ..pop()
      ..pop();
    await wait(tester);
    expect(find.text('앞 화면'), findsOneWidget);
    expect(find.text('편집 화면'), findsNothing);

    vm.gate!.complete();
    await wait(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('앞 화면'), findsOneWidget);
  });
}
