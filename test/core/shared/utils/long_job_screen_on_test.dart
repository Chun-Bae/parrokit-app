// 오래 걸리는 일을 기다리는 동안 화면이 꺼지지 않는지(손님 눈 목록 30 '주2', 12-26).
//
// 자막 영상 만들기·백업·클립 옮기기·문장 가져오기는 몇 분 걸리는데, 기다리는 사람은
// 손을 안 댄다. 전에는 폰에 정해 둔 시간(보통 30초)이 지나면 화면이 꺼졌고,
// 아이폰은 그때 일도 멈췄다. 끝나면(잘됐든 안됐든, 창이 닫혔든) 놓아야 한다.
//
// 실행: flutter test test/core/shared/utils/long_job_screen_on_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';
import 'package:parrokit/features/collection/clip/export/presentation/subtitle_export_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_import_sheet.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';

class _Burn extends Fake implements SubtitleBurnService {
  final done = Completer<SubtitleBurnResult>();

  @override
  Future<SubtitleBurnResult> burn({
    required String videoPath,
    required List<Segment> segments,
    required String clipTitle,
    required Duration videoLength,
    SubtitleBurnOptions options = const SubtitleBurnOptions(),
    void Function(double progress)? onProgress,
  }) =>
      done.future;

  @override
  Future<void> cancel() async {}
}

void main() {
  var on = false;

  void listen(WidgetTester tester) {
    on = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('parrokit/screen_on'), (call) async {
      on = call.arguments as bool;
      return null;
    });
    KeepScreenOn.start();
  }

  Future<void> show(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

  group('자막 영상 만들기', () {
    Future<_Burn> start(WidgetTester tester) async {
      listen(tester);
      final burn = _Burn();
      await show(
        tester,
        SubtitleExportSheet(
          videoPath: '/tmp/in.mp4',
          segments: const [],
          clipTitle: '카페에서',
          videoLength: const Duration(minutes: 5),
          service: burn,
        ),
      );
      expect(on, isFalse, reason: '아직 시작하지 않았다');
      await tester.tap(find.byKey(const ValueKey('subtitle-export-start')));
      await tester.pump();
      expect(on, isTrue);
      return burn;
    }

    testWidgets('만드는 동안 켜 두고, 다 되면 놓는다', (tester) async {
      final burn = await start(tester);
      burn.done.complete(const SubtitleBurnResult(path: '/tmp/a.mp4'));
      await tester.pump();
      expect(on, isFalse);
      KeepScreenOn.reset();
    });

    testWidgets('만들다 창이 사라져도 놓는다', (tester) async {
      await start(tester);
      await show(tester, const SizedBox());
      expect(on, isFalse);
      KeepScreenOn.reset();
    });
  });

  testWidgets('백업: 도는 동안 켜 두고, 실패해도 놓는다', (tester) async {
    listen(tester);
    final done = Completer<void>();
    await show(
      tester,
      BackupProgressDialog(
          type: BackupDialogType.backup, onStart: (_) => done.future),
    );
    // 백업은 묻지 않고 뜨자마자 시작한다(12-28).
    await tester.pump();
    expect(find.text('백업 시작'), findsNothing);
    expect(on, isTrue);
    done.completeError(Exception('disk'));
    await tester.pump();
    await tester.pump();
    expect(find.text('백업하지 못했어요.'), findsOneWidget);
    expect(on, isFalse);
    KeepScreenOn.reset();
  });

  testWidgets('문장 가져오기: 옮기는 동안 켜 두고, 끝나면 놓는다', (tester) async {
    listen(tester);
    final added = Completer<String?>();
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showSentenceImportSheet(
              context,
              items: const [ImportedSentence(text: 'One', translation: '하나')],
              defaultLanguage: '영어',
              existingKeys: const {},
              addSome: (_) async => [await added.future],
              removeSome: (_) async {},
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1개 가져오기'));
    await tester.pump();
    expect(on, isTrue);
    added.complete('id');
    await tester.pumpAndSettle();
    expect(on, isFalse);
    KeepScreenOn.reset();
  });

  testWidgets('클립 옮기기: 덮개가 도는 동안 켜 두고, 끝나면 놓는다', (tester) async {
    listen(tester);
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    final clips = ClipProvider(db, currentUid: () => null);
    clips.startStorageTransfer(3, '옮기는 중');
    expect(on, isTrue);
    clips.updateStorageTransfer(2, '2개째');
    expect(on, isTrue);
    clips.endStorageTransfer();
    expect(on, isFalse);

    clips.startStorageTransfer(1, '옮기는 중');
    expect(on, isTrue);
    clips.dispose();
    expect(on, isFalse, reason: '도는 채로 사라져도 놓는다');
    await tester.runAsync(db.close);
    await tester.pump(const Duration(seconds: 1));
    KeepScreenOn.reset();
  });
}
