// 영상 만들 모델을 고르는 창(정리 잡 반복 382).
//
// 음성 쪽 고르기 창 셋과 같은 `StudioChoiceSheet`인데 기본 줄이 없다. 모델에
// 따라 패롯이 크게 다르게 드는 자리라 누른 것과 고른 것이 같은지 본다.
//
// 실행: flutter test test/features/content_studio/video_model_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';
import 'package:parrokit/features/content-studio/video/presentation/widgets/video_model_selection_sheet.dart';

class _Video extends ChangeNotifier implements VideoProvider {
  @override
  String model = veo31Models.first.id;

  /// 화면이 고르라고 시킨 모델.
  final picked = <String>[];

  @override
  void updateModel(String newModel) {
    picked.add(newModel);
    model = newModel;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  const screen = Size(440, 1000);
  const title = '영상 만들 모델 고르기';

  Future<_Video> open(WidgetTester tester, {String? chosen}) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = _Video();
    if (chosen != null) provider.model = chosen;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => VideoModelSelectionSheet(provider: provider),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return provider;
  }

  List<String> checked(WidgetTester tester) => [
        for (final model in veo31Models)
          if (find
              .descendant(
                  of: find.widgetWithText(ListTile, model.name),
                  matching: find.byIcon(Icons.check_circle_rounded))
              .evaluate()
              .isNotEmpty)
            model.name,
      ];

  test('모델이 둘 이상이다', () {
    expect(veo31Models.length, greaterThanOrEqualTo(2));
  });

  testWidgets('제목과 모델마다 이름·설명이 다 보이고, 창은 내용만큼만 크다', (tester) async {
    await open(tester);

    expect(find.text(title), findsOneWidget);
    for (final model in veo31Models) {
      expect(find.widgetWithText(ListTile, model.name), findsOneWidget);
      expect(find.text(model.description), findsOneWidget);
    }
    final height = tester.getSize(find.byType(VideoModelSelectionSheet)).height;
    expect(height, lessThan(screen.height * 0.85));
    // 제목·손잡이·여백에 줄 높이를 더한 만큼이다.
    final rows = veo31Models
        .map(
            (m) => tester.getSize(find.widgetWithText(ListTile, m.name)).height)
        .reduce((a, b) => a + b);
    expect(height, greaterThan(rows));
    expect(height, lessThan(rows + 160));
  });

  testWidgets('고른 모델에만 체크가 붙고 굵게, 테마의 주 색으로 보인다', (tester) async {
    final second = veo31Models[1];
    await open(tester, chosen: second.id);

    expect(checked(tester), [second.name]);
    final primary =
        Theme.of(tester.element(find.text(title))).colorScheme.primary;
    expect(tester.widget<Icon>(find.byIcon(Icons.check_circle_rounded)).color,
        primary);
    final chosen = tester.widget<Text>(find.text(second.name)).style!;
    expect(chosen.fontWeight, FontWeight.bold);
    expect(chosen.color, primary);
    final other = tester.widget<Text>(find.text(veo31Models.first.name)).style!;
    expect(other.fontWeight, FontWeight.normal);
    expect(other.color, isNot(primary));
  });

  testWidgets('목록에 없는 모델이 골라져 있으면 어느 줄에도 체크가 없다', (tester) async {
    // 음성 쪽과 달리 기본 줄을 대신 고른 것으로 보지 않는다.
    await open(tester, chosen: 'retired-model');

    expect(checked(tester), isEmpty);
  });

  testWidgets('모델을 누르면 그 모델로 바꾸고 닫힌다', (tester) async {
    final last = veo31Models.last;
    final provider = await open(tester);
    await tester.tap(find.text(last.name));
    await tester.pumpAndSettle();

    expect(provider.picked, [last.id]);
    expect(find.text(title), findsNothing);
  });
}
