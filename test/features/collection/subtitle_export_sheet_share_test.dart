// 자막 넣어 내보내기 창의 나머지 길(정리 잡 반복 504).
//
// 흐름(안내·진행률·실패·그만두기)은 `subtitle_export_sheet_test`가 본다. 남은
// 것: 창을 여는 함수(만드는 동안에는 안 닫힌다), 다 만든 뒤의 공유, 만드는 중에
// 창이 사라지면 굽던 것을 멈추기(그만두기를 이미 눌렀으면 또 멈추지 않기),
// 영상 파일이 있는지 미리 보기.
//
// 실행: flutter test test/features/collection/subtitle_export_sheet_share_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';
import 'package:parrokit/features/collection/clip/export/presentation/subtitle_export_sheet.dart';

/// 굽지 않고 [completer]나 [result]로 답하는 가짜.
class _Burn implements SubtitleBurnService {
  SubtitleBurnResult result = const SubtitleBurnResult(path: '/tmp/out.mp4');
  Completer<SubtitleBurnResult>? completer;
  int canceled = 0;

  @override
  Future<SubtitleBurnResult> burn({
    required String videoPath,
    required List<Segment> segments,
    required String clipTitle,
    required Duration videoLength,
    SubtitleBurnOptions options = const SubtitleBurnOptions(),
    void Function(double progress)? onProgress,
  }) =>
      completer?.future ?? Future.value(result);

  @override
  Future<void> cancel() async {
    canceled++;
    final c = completer;
    if (c != null && !c.isCompleted) {
      c.complete(const SubtitleBurnResult(canceled: true));
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Burn burn;
  setUp(() => burn = _Burn());

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SubtitleExportSheet(
          videoPath: '/tmp/in.mp4',
          segments: const [],
          clipTitle: '카페에서',
          videoLength: const Duration(minutes: 1),
          service: burn,
        ),
      ),
    ));
    await tester.pump();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  /// 클립 화면 위에 창을 연다.
  Future<void> openOverClip(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('클립')),
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showSubtitleExportSheet(context,
                      videoPath: '/tmp/in.mp4',
                      segments: const [],
                      clipTitle: '카페에서',
                      videoLength: const Duration(minutes: 1),
                      service: burn),
                  child: const Text('열기'),
                ),
              ),
            ),
          )),
          child: const Text('클립으로'),
        ),
      ),
    ));
    await tester.tap(find.text('클립으로'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('열기'));
    // 만드는 동안에는 막대가 돌아 다 멈추지 않는다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder sheet() => find.byType(SubtitleExportSheet);

  testWidgets('만드는 동안에는 밖을 누르거나 끌어내려도 안 닫힌다', (tester) async {
    burn.completer = Completer();
    await openOverClip(tester);
    expect(tester.widget<SubtitleExportSheet>(sheet()).clipTitle, '카페에서');

    await tester.tapAt(const Offset(10, 60)); // 밖
    await settle(tester);
    expect(sheet(), findsOneWidget);
    await tester.fling(
        find.text(subtitleExportTitle), const Offset(0, 400), 2000);
    await settle(tester);
    expect(sheet(), findsOneWidget);
    expect(burn.canceled, 0);
  });

  testWidgets('못 만들었으면 밖을 눌러 닫는다', (tester) async {
    burn.result = const SubtitleBurnResult(message: '넣을 자막이 없어요.');
    await openOverClip(tester);
    await tester.tapAt(const Offset(10, 60));
    await settle(tester);
    expect(sheet(), findsNothing);
    expect(find.text('클립'), findsOneWidget);
  });

  // 누른 쪽과 만들기가 끝난 쪽이 둘 다 닫으려 해서 클립 화면까지 닫혔다(12-29).
  testWidgets('그만두면 창만 닫히고 클립 화면은 남는다', (tester) async {
    burn.completer = Completer();
    await openOverClip(tester);
    await tester.tap(find.byKey(const ValueKey('subtitle-export-cancel')));
    await settle(tester);
    expect(sheet(), findsNothing);
    expect(find.text('클립'), findsOneWidget);
  });

  group('공유', () {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    late List<Map<Object?, Object?>> shared;
    late String answer;
    setUp(() {
      shared = [];
      answer = 'com.apple.UIKit.activity.SaveToCameraRoll';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(share, (call) async {
        shared.add(call.arguments as Map<Object?, Object?>);
        return answer;
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(share, null));

    Future<void> waitForShare(WidgetTester tester) async {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await settle(tester);
    }

    testWidgets('다 만들면 공유 창을 바로 열고, 보냈으면 창을 닫는다', (tester) async {
      await openOverClip(tester);
      await waitForShare(tester);
      expect(shared, hasLength(1));
      expect((shared.single['paths'] as List).single, '/tmp/out.mp4');
      expect(shared.single['text'], isNull, reason: '영상만 보낸다');
      expect(shared.single['originWidth'], greaterThan(0), reason: '아이패드');
      expect(sheet(), findsNothing);
      expect(find.text('클립'), findsOneWidget);
    });

    testWidgets('공유 창을 그냥 닫으면 다시 공유할 수 있다', (tester) async {
      answer = '';
      await openOverClip(tester);
      await waitForShare(tester);
      expect(find.text(subtitleExportDoneText), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('subtitle-export-share')));
      await waitForShare(tester);
      expect(shared, hasLength(2));
      expect(sheet(), findsOneWidget);
    });
  });

  // 안드로이드 공유 창엔 기기에 저장하는 칸이 없다(안드로이드 점검 46번).
  // 안드로이드에선 저장 단추를 따로 두고, 아이폰은 공유 창의 '비디오 저장'을 쓴다.
  group('기기에 저장', () {
    Future<List<String>> pumpWith(WidgetTester tester,
        {required bool canSave, String? answer = '/saved/out.mp4'}) async {
      final asked = <String>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SubtitleExportSheet(
            videoPath: '/tmp/in.mp4',
            segments: const [],
            clipTitle: '카페에서',
            videoLength: const Duration(minutes: 1),
            service: burn,
            canSaveToDevice: canSave,
            saveToDevice: (path) async {
              asked.add(path);
              return answer;
            },
          ),
        ),
      ));
      await tester.pump();
      return asked;
    }

    testWidgets('안드로이드면 저장 단추가 있고 만든 파일을 저장 창에 넘긴다', (tester) async {
      final asked = await pumpWith(tester, canSave: true);
      expect(find.text(subtitleExportDoneText), findsOneWidget);
      expect(find.text(subtitleExportShareLabel), findsOneWidget);
      expect(find.text(subtitleExportSaveLabel), findsOneWidget);
      await tapKey(tester, 'subtitle-export-save');
      await tester.pump();
      expect(asked, ['/tmp/out.mp4']);
    });

    testWidgets('아이폰이면 저장 단추가 없다', (tester) async {
      await pumpWith(tester, canSave: false);
      expect(find.byKey(const ValueKey('subtitle-export-save')), findsNothing);
      expect(find.text(subtitleExportDoneText), findsOneWidget);
    });
  });

  testWidgets('만드는 중에 창이 사라지면 굽던 것을 한 번 멈춘다', (tester) async {
    burn.completer = Completer();
    await pumpSheet(tester);
    await tester.pumpWidget(const SizedBox());
    expect(burn.canceled, 1);
  });

  testWidgets('그만두기를 이미 눌렀으면 창이 사라질 때 또 멈추지 않는다', (tester) async {
    burn.completer = Completer();
    await pumpSheet(tester);
    await tapKey(tester, 'subtitle-export-cancel');
    await tester.pump();
    expect(burn.canceled, 1);
    await tester.pumpWidget(const SizedBox());
    expect(burn.canceled, 1);
  });

  testWidgets('다 만든 뒤에 창이 사라지면 멈추라고 하지 않는다', (tester) async {
    await pumpSheet(tester);
    await tester.pump();
    expect(find.byKey(const ValueKey('subtitle-export-share')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(burn.canceled, 0);
  });

  test('영상 파일이 있는지 미리 본다', () async {
    final dir = await Directory.systemTemp.createTemp('export_exists');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/v.mp4')..writeAsBytesSync([0]);
    expect(await videoExists(file.path), isTrue);
    expect(await videoExists('${dir.path}/none.mp4'), isFalse);
  });
}
