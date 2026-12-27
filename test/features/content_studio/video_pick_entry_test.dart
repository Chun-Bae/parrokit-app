// 클립 만들기의 첫 화면('여기를 눌러 영상 고르기')과 영상 고르기 창
// (정리 잡 반복 391).
//
// 클립을 만드는 길의 맨 처음이다. 화면 테스트가 없었다. 틀리면 '파일에서'를
// 눌렀는데 사진첩이 열리거나, 영상을 불러오는 중에 또 눌려 고르기가 두 번 돈다.
//
// 실행: flutter test test/features/content_studio/video_pick_entry_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/empty_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/video_picker_sheet.dart';

void main() {
  const hint = '여기를 눌러 영상 고르기';
  const fromFile = '파일에서 고르기';
  const fromPhotos = '사진에서 고르기';

  Future<List<String>> pump(
      WidgetTester tester, Widget Function(List<String> calls) build) async {
    tester.view.physicalSize = const Size(440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: build(calls)),
    ));
    return calls;
  }

  group('클립 만들기 첫 화면', () {
    Future<List<String>> open(WidgetTester tester, {bool loading = false}) =>
        pump(
            tester,
            (calls) => EmptyState(
                  isLoading: loading,
                  onPick: () => calls.add('file'),
                  onPickFromPhotos: () => calls.add('photos'),
                ));

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.text(hint));
      await tester.pumpAndSettle();
    }

    testWidgets('영상을 고르라고 안내한다', (tester) async {
      await open(tester);

      expect(find.text(hint), findsOneWidget);
      expect(find.text('자막을 붙일 영상이나 음성 · 클립 하나에 5분까지'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    // 영상 파일만 없어진 클립을 고칠 때. 자막까지 사라진 것처럼 보이지 않게
    // 한다(손님 눈 목록 29 '부2', 12-26).
    testWidgets('적어 둔 자막이 있으면 그대로라고 알린다', (tester) async {
      await pump(
          tester,
          (_) =>
              EmptyState(keptLines: 6, onPick: () {}, onPickFromPhotos: () {}));
      expect(find.text('적어 둔 자막 6줄은 그대로예요'), findsOneWidget);
    });

    testWidgets('누르면 영상 추가 창이 뜨고 두 가지 길을 보인다', (tester) async {
      final calls = await open(tester);
      await openSheet(tester);

      expect(find.text('영상 추가'), findsOneWidget);
      expect(find.text(fromFile), findsOneWidget);
      expect(find.text(fromPhotos), findsOneWidget);
      // 창을 띄운 것만으로는 아무것도 고르지 않는다.
      expect(calls, isEmpty);
    });

    testWidgets('글자가 아니라 카드 안쪽이나 바깥 여백을 눌러도 창이 뜬다', (tester) async {
      await open(tester);
      final card = tester.getRect(find.byType(EmptyState));

      // 테두리 안쪽의 빈 곳.
      await tester.tapAt(card.topLeft + const Offset(40, 40));
      await tester.pumpAndSettle();
      expect(find.text('영상 추가'), findsOneWidget);
      await tester.tapAt(const Offset(20, 900));
      await tester.pumpAndSettle();
      expect(find.text('영상 추가'), findsNothing);

      // 테두리 바깥 여백(16) 안.
      await tester.tapAt(card.topLeft + const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('영상 추가'), findsOneWidget);
    });

    testWidgets('파일에서 고르기를 누르면 창을 닫고 파일 고르기만 시킨다', (tester) async {
      final calls = await open(tester);
      await openSheet(tester);
      await tester.tap(find.text(fromFile));
      await tester.pumpAndSettle();

      expect(calls, ['file']);
      expect(find.text('영상 추가'), findsNothing);
    });

    testWidgets('사진에서 고르기를 누르면 창을 닫고 사진 고르기만 시킨다', (tester) async {
      final calls = await open(tester);
      await openSheet(tester);
      await tester.tap(find.text(fromPhotos));
      await tester.pumpAndSettle();

      expect(calls, ['photos']);
      expect(find.text('영상 추가'), findsNothing);
    });

    testWidgets('고르지 않고 창을 닫으면 아무 일도 없다', (tester) async {
      final calls = await open(tester);
      await openSheet(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.text('영상 추가'), findsNothing);
      expect(calls, isEmpty);
    });

    testWidgets('영상을 불러오는 중에는 그렇게 알리고, 눌러도 창이 뜨지 않는다', (tester) async {
      final calls = await open(tester, loading: true);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('영상을 불러오는 중...'), findsOneWidget);
      expect(find.text(hint), findsNothing);

      await tester.tapAt(tester.getCenter(find.byType(EmptyState)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('영상 추가'), findsNothing);
      expect(calls, isEmpty);
    });
  });

  group('영상 고르기 창', () {
    testWidgets('제목을 안 주면 영상 고르기라고 적는다', (tester) async {
      final calls = await pump(
          tester,
          (calls) => Builder(
                builder: (context) => TextButton(
                  onPressed: () => showVideoPickerSheet(
                    context: context,
                    onPickFile: () => calls.add('file'),
                    onPickPhotos: () => calls.add('photos'),
                  ),
                  child: const Text('바꾸기'),
                ),
              ));
      await tester.tap(find.text('바꾸기'));
      await tester.pumpAndSettle();

      expect(find.text('영상 고르기'), findsOneWidget);
      // 파일이 위, 사진이 아래다.
      expect(tester.getCenter(find.text(fromFile)).dy,
          lessThan(tester.getCenter(find.text(fromPhotos)).dy));

      await tester.tap(find.text(fromPhotos));
      await tester.pumpAndSettle();
      expect(calls, ['photos']);
    });
  });
}
