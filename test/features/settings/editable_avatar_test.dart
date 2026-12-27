// 프로필 사진을 누르면 뜨는 창: 사진에서 고르기 · 지금 사진 지우기
// (정리 잡 반복 392).
//
// 고른 것을 한 글자열로 돌려준다 — 고른 파일의 길, 또는 **빈 글이면 지운다**.
// 화면 테스트가 없었다. 틀리면 창만 닫았는데 사진이 지워지거나, 사진이 없는데
// 지우기가 뜬다.
//
// 실행: flutter test test/features/settings/editable_avatar_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/editable_avatar.dart';

/// 가로세로 1점짜리 투명 PNG.
const _png = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

void main() {
  const pickFromPhotos = '사진에서 고르기';
  const removePhoto = '지금 사진 지우기';
  const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');

  /// 사진첩이 돌려줄 길(null이면 고르지 않고 닫은 것).
  String? pickedPath;
  final pickerCalls = <MethodCall>[];

  setUp(() {
    pickedPath = null;
    pickerCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pickerChannel, (call) async {
      pickerCalls.add(call);
      return pickedPath;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pickerChannel, null));

  Future<List<String>> open(WidgetTester tester,
      {String? photoUrl, bool editable = true}) async {
    tester.view.physicalSize = const Size(440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: EditableAvatar(
            photoUrl: photoUrl,
            onSelected: editable ? selected.add : null,
          ),
        ),
      ),
    ));
    return selected;
  }

  Future<void> tapAvatar(WidgetTester tester) async {
    await tester.tap(find.byType(EditableAvatar));
    await tester.pumpAndSettle();
  }

  /// 창의 줄을 누르고, 사진첩의 답이 돌아올 때까지 넘긴다.
  Future<void> choose(WidgetTester tester, String line) async {
    await tester.tap(find.text(line));
    await tester.pumpAndSettle();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }

  testWidgets('사진이 없으면 사람 그림과 연필 표시가 보인다', (tester) async {
    await open(tester);

    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
  });

  testWidgets('빈 글도 사진이 없는 것으로 본다', (tester) async {
    await open(tester, photoUrl: '');
    expect(find.byIcon(Icons.person_outline), findsOneWidget);

    await tapAvatar(tester);
    expect(find.text(pickFromPhotos), findsOneWidget);
    expect(find.text(removePhoto), findsNothing);
  });

  testWidgets('사진이 없을 때 누르면 고르기만 있고 지우기는 없다', (tester) async {
    final selected = await open(tester);
    await tapAvatar(tester);

    expect(find.text(pickFromPhotos), findsOneWidget);
    expect(find.text(removePhoto), findsNothing);
    expect(selected, isEmpty);
  });

  testWidgets('사진에서 고르면 고른 파일의 길을 돌려준다', (tester) async {
    pickedPath = '/photos/me.jpg';
    final selected = await open(tester);
    await tapAvatar(tester);
    await choose(tester, pickFromPhotos);

    expect(selected, ['/photos/me.jpg']);
    expect(find.text(pickFromPhotos), findsNothing);
    // 사진첩에서, 화질 80으로.
    expect(pickerCalls, hasLength(1));
    expect(pickerCalls.single.method, 'pickImage');
    final args = pickerCalls.single.arguments as Map;
    expect(args['source'], 1, reason: '1은 사진첩(0은 카메라)');
    expect(args['imageQuality'], 80);
  });

  testWidgets('사진첩에서 고르지 않고 돌아오면 아무것도 바꾸지 않는다', (tester) async {
    pickedPath = null;
    final selected = await open(tester);
    await tapAvatar(tester);
    await choose(tester, pickFromPhotos);

    expect(pickerCalls, hasLength(1));
    expect(selected, isEmpty);
  });

  testWidgets('창을 그냥 닫으면 사진첩도 안 열고 아무것도 바꾸지 않는다', (tester) async {
    final selected = await open(tester);
    await tapAvatar(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.text(pickFromPhotos), findsNothing);
    expect(pickerCalls, isEmpty);
    expect(selected, isEmpty);
  });

  testWidgets('바꿀 수 없는 자리에서는 눌러도 창이 뜨지 않는다', (tester) async {
    await open(tester, editable: false);
    await tapAvatar(tester);

    expect(find.text(pickFromPhotos), findsNothing);
  });

  group('사진이 있을 때', () {
    late Directory dir;
    late String photo;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('editable_avatar');
      photo = '${dir.path}/me.png';
      File(photo).writeAsBytesSync(_png);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('기기에 있는 사진이면 그 파일을 보이고 사람 그림은 없다', (tester) async {
      await open(tester, photoUrl: photo);

      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as FileImage).file.path, photo);
      expect(find.byIcon(Icons.person_outline), findsNothing);
      expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    });

    testWidgets('누르면 고르기와 지우기가 둘 다 나온다', (tester) async {
      final selected = await open(tester, photoUrl: photo);
      await tapAvatar(tester);

      expect(find.text(pickFromPhotos), findsOneWidget);
      expect(find.text(removePhoto), findsOneWidget);
      expect(selected, isEmpty);
    });

    testWidgets('지금 사진 지우기를 누르면 빈 글을 돌려준다(지우라는 뜻). 사진첩은 안 연다', (tester) async {
      final selected = await open(tester, photoUrl: photo);
      await tapAvatar(tester);
      await choose(tester, removePhoto);

      expect(selected, ['']);
      expect(pickerCalls, isEmpty);
      expect(find.text(removePhoto), findsNothing);
    });

    testWidgets('창을 그냥 닫으면 사진을 지우지 않는다', (tester) async {
      final selected = await open(tester, photoUrl: photo);
      await tapAvatar(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.text(removePhoto), findsNothing);
      expect(selected, isEmpty);
    });

    testWidgets('사진에서 다시 고르면 새 파일의 길을 돌려준다(지우지 않는다)', (tester) async {
      pickedPath = '/photos/new.jpg';
      final selected = await open(tester, photoUrl: photo);
      await tapAvatar(tester);
      await choose(tester, pickFromPhotos);

      expect(selected, ['/photos/new.jpg']);
    });
  });

  // 전에는 이름 없는 `GestureDetector`라 Tab이 건너뛰고, 화면 읽기로는 무엇을
  // 하는 단추인지 알 수 없었다(손님 눈 목록 17 '제', 12-25 에뮬레이터).
  testWidgets('이름이 있는 단추고, Tab이 서면 띠가 보이며 Enter로 창이 열린다', (tester) async {
    await open(tester);
    expect(tester.getSemantics(find.bySemanticsLabel('프로필 사진 바꾸기')),
        containsSemantics(isButton: true, hasTapAction: true));

    BoxDecoration ring() => tester
        .widget<DecoratedBox>(find.descendant(
            of: find.byType(KeyboardFocusRing),
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground)))
        .decoration as BoxDecoration;
    expect(ring().border, isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(ring().border, isNotNull);
    expect(find.text(pickFromPhotos), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(pickFromPhotos), findsOneWidget);
  });
}
