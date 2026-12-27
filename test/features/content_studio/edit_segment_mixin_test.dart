// 자막 구간 편집 mixin: 더하기·빼기·맞추기·끌기·검사(정리 잡 반복 244).
//
// `edit_segment_mixin.dart`는 자막 구간(A~B)의 시각을 다룬다. 깨지면 구간이 서로
// 겹치거나 영상 밖으로 나가는데, 화면은 그대로 그려서 조용하다. 이유 문구
// (`adjustReasonFor`)만 묶여 있었다.
//
// - 더하면 앞 구간의 끝을 새 구간의 시작으로 / 하나뿐이면 빼지 않고 알린다
// - 개수 맞추기: 늘릴 때 앞 끝을 잇고, 줄일 때 뒤에서부터
// - 시작 끌기: 앞 구간 끝 + 50ms 아래로, 제 끝 - 50ms 위로 못 간다
// - 끝 끌기: 뒤 구간 시작 - 50ms·영상 길이 위로, 제 시작 + 50ms 아래로 못 간다
// - 검사: 겹치면 옮기고 이유를 알린다. 안 바뀌면 알리지 않는다. 못 읽는 글은 그대로 둔다
//
// 실행: flutter test test/features/content_studio/edit_segment_mixin_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/clip_form_data.dart';
import 'package:parrokit/features/content-studio/captioning/domain/utils/timecode_service.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_segment_mixin.dart';

class _Host extends ChangeNotifier with EditSegmentMixin {
  @override
  final TextEditingController durationCtl = TextEditingController();
  int notified = 0;

  @override
  void notifyListeners() {
    notified++;
    super.notifyListeners();
  }
}

String t(int ms) => TimecodeService().msToMMSSmmm(ms);

void main() {
  late _Host host;
  setUp(() => host = _Host());
  tearDown(() => host.disposeSegmentForms());

  void put(int i, int start, int end) => host.setSegmentAt(i,
      start: t(start), end: t(end), original: '', pron: '', ko: '');
  List<(String, String)> ranges() =>
      [for (final f in host.segmentForms) (f.startCtl.text, f.endCtl.text)];

  group('더하기·빼기', () {
    test('처음 하나는 비어 있고, 더하면 앞 끝을 시작으로 잇는다', () {
      host.initSegmentForms();
      expect(ranges(), [('', '')]);
      put(0, 1000, 2500);
      host.addSegment();
      expect(ranges(), [(t(1000), t(2500)), (t(2500), '')]);
      expect(host.segmentForms[1].endCtl.text, isEmpty);
    });

    test('하나뿐이면 빼지 않고, 둘 이상이면 고른 것을 뺀다', () {
      host.initSegmentForms();
      host.removeSegment(0);
      expect(host.segmentForms, hasLength(1));
      host.ensureSegmentFormsLength(3);
      put(0, 0, 1000);
      put(1, 1000, 2000);
      put(2, 2000, 3000);
      host.removeSegment(1);
      expect(ranges(), [(t(0), t(1000)), (t(2000), t(3000))]);
    });

    test('개수 맞추기: 늘릴 때 앞 끝을 잇고, 줄일 때 뒤에서부터', () {
      host.initSegmentForms();
      put(0, 0, 700);
      host.ensureSegmentFormsLength(3);
      expect(ranges(), [(t(0), t(700)), (t(700), ''), ('', '')]);
      put(1, 700, 900);
      host.ensureSegmentFormsLength(1);
      expect(ranges(), [(t(0), t(700))]);
    });

    test('값 넣기는 다섯 칸을 모두 쓴다', () {
      host.initSegmentForms();
      host.setSegmentAt(0,
          start: t(1), end: t(2), original: 'Hi', pron: '하이', ko: '안녕');
      final f = host.segmentForms.single;
      expect([f.originalCtl.text, f.pronCtl.text, f.koCtl.text],
          ['Hi', '하이', '안녕']);
    });

    test('범위 쓰기는 ms를 시각 글로, 없는 자리는 무시', () {
      host.initSegmentForms();
      host.updateSegmentRange(0, startMs: 61234, endMs: 62000);
      expect(ranges(), [('01:01.234', '01:02.000')]);
      final before = host.notified;
      host.updateSegmentRange(5, startMs: 0, endMs: 1);
      host.updateSegmentRange(-1, startMs: 0, endMs: 1);
      expect(host.notified, before);
    });

    // 자리 수와 꼭 같은 번호도 없는 자리다(정리 잡 반복 943). 없는 자리는 5·9·-1로만
    // 봐서 `index >= segmentForms.length`를 `>`로 바꿔도 통과했다 - 바뀌면 **마지막
    // 다음 번호에서 조용히 돌아서지 않고 터진다**(구간을 지운 직후 옛 번호로 불릴 때).
    test('자리 수와 꼭 같은 번호도 없는 자리로 본다(범위 쓰기·끌기·검사)', () {
      host.ensureSegmentFormsLength(2);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
      final n = host.segmentForms.length;
      final before = host.notified;

      host.updateSegmentRange(n, startMs: 0, endMs: 1);
      host.adjustSegmentStartConstrained(n, 100);
      host.adjustSegmentEndConstrained(n, 100);
      expect(host.validateSegmentAt(n), isTrue);

      expect(host.notified, before);
      expect(ranges(), [(t(1000), t(2000)), (t(3000), t(4000))]);
    });
  });

  group('시작 끌기', () {
    setUp(() {
      host.ensureSegmentFormsLength(2);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
    });

    test('앞 구간 끝 + 50ms 아래로 못 간다', () {
      host.adjustSegmentStartConstrained(1, -5000);
      expect(ranges()[1], (t(2050), t(4000)));
    });

    test('첫 구간은 0 아래로 못 간다', () {
      host.adjustSegmentStartConstrained(0, -5000);
      expect(ranges()[0], (t(0), t(2000)));
    });

    test('제 끝 - 50ms 위로 못 간다', () {
      host.adjustSegmentStartConstrained(1, 5000);
      expect(ranges()[1], (t(3950), t(4000)));
    });

    test('0만큼은 아무 일도 없다', () {
      final before = host.notified;
      host.adjustSegmentStartConstrained(1, 0);
      expect(host.notified, before);
    });
  });

  group('끝 끌기', () {
    setUp(() {
      host.ensureSegmentFormsLength(2);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
    });

    test('뒤 구간 시작 - 50ms 위로 못 간다', () {
      host.adjustSegmentEndConstrained(0, 5000);
      expect(ranges()[0], (t(1000), t(2950)));
    });

    test('마지막 구간은 영상 길이 위로 못 간다', () {
      host.durationCtl.text = '4500';
      host.adjustSegmentEndConstrained(1, 5000);
      expect(ranges()[1], (t(3000), t(4500)));
    });

    test('영상 길이를 모르면 막지 않는다', () {
      host.adjustSegmentEndConstrained(1, 5000);
      expect(ranges()[1], (t(3000), t(9000)));
      // 큰 값도 자르지 않는다(상한은 int 최대). 분이 두 자리를 넘으면 글이
      // 길어져 다시 읽지 못한다 — 지금 동작. 손으로 끌어서는 닿지 않는 값이다.
      host.adjustSegmentEndConstrained(1, 100000000);
      expect(host.segmentForms[1].endCtl.text, t(100009000));
    });

    test('제 시작 + 50ms 아래로 못 간다', () {
      host.adjustSegmentEndConstrained(0, -5000);
      expect(ranges()[0], (t(1000), t(1050)));
    });

    // 길이 칸이 '0'이면 모르는 것이다(정리 잡 반복 943). `ms > 0`을 `>= 0`으로 바꿔도
    // 통과했다 - 바뀌면 영상 길이를 읽기 전(0)에는 **끝을 끌어도 제 시작 + 50ms에
    // 붙어 움직이지 않는다.**
    test("영상 길이 칸이 '0'이면 모르는 것으로 보고 막지 않는다", () {
      host.durationCtl.text = '0';
      host.adjustSegmentEndConstrained(1, 5000);
      expect(ranges()[1], (t(3000), t(9000)));
    });
  });

  group('검사', () {
    setUp(() {
      host.ensureSegmentFormsLength(3);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
      put(2, 5000, 6000);
    });

    test('겹치지 않으면 그대로 두고 맞다고 한다', () {
      expect(host.validateSegmentAt(1), isTrue);
      expect(ranges()[1], (t(3000), t(4000)));
    });

    test('앞 구간과 겹치면 시작을 앞 끝 + 50ms로', () {
      host.segmentForms[1].startCtl.text = t(1500);
      expect(host.validateSegmentAt(1), isTrue);
      expect(ranges()[1], (t(2050), t(4000)));
    });

    test('뒤 구간과 겹치면 끝을 뒤 시작 - 50ms로', () {
      host.segmentForms[1].endCtl.text = t(5500);
      host.validateSegmentAt(1);
      expect(ranges()[1], (t(3000), t(4950)));
    });

    test('끝이 시작보다 앞이면 끝을 시작 + 50ms로', () {
      host.segmentForms[1].endCtl.text = t(2500);
      host.validateSegmentAt(1);
      expect(ranges()[1], (t(3000), t(3050)));
    });

    test('못 읽는 글이나 없는 자리는 그대로 두고 맞다고 한다', () {
      host.segmentForms[1].startCtl.text = '1초';
      expect(host.validateSegmentAt(1), isTrue);
      expect(host.segmentForms[1].startCtl.text, '1초');
      expect(host.validateSegmentAt(9), isTrue);
    });

    // 0은 잘못된 시각이 아니다(정리 잡 반복 943). 검사 테스트가 다 1초부터라
    // `startMs < 0 || endMs < 0`을 `<= 0`으로 바꿔도 통과했다 - 바뀌면 **영상 맨
    // 앞(00:00.000)에서 시작하는 구간마다 '시간 형식을 다시 확인해 주세요'가 뜬다.**
    test('0에서 시작하는 구간은 형식 오류가 아니다', () {
      put(0, 0, 2000);
      expect(host.validateSegmentAt(0), isTrue);
      expect(ranges()[0], (t(0), t(2000)));

      // 시각이 있던 구간의 끝을 0으로 치면 끝을 시작 + 50ms로 옮긴다.
      host.segmentForms[0].endCtl.text = t(0);
      expect(host.validateSegmentAt(0), isTrue);
      expect(ranges()[0], (t(0), t(50)));

      // 새 구간의 0은 아직 안 넣은 것이라 그대로 둔다(12-26).
      put(0, 0, 0);
      expect(host.validateSegmentAt(0), isTrue);
      expect(ranges()[0], (t(0), t(0)));
    });

    // 끝이 영상 끝과 꼭 같으면 영상 길이 탓이 아니다. `endMs > upperBound`를
    // `>=`로 바꿔도 통과했다 - 바뀌면 앞 구간과 겹쳐서 옮긴 것인데 **'영상 길이에
    // 맞춰 B를 옮겼어요'라고 틀린 까닭을 말한다.**
    test('옮긴 까닭: 끝이 영상 끝과 꼭 같으면 겹침, 넘으면 영상 길이', () {
      expect(
          EditSegmentMixin.adjustReasonFor(500, 3000, 1050, 3000,
              upperIsVideoEnd: true),
          '앞뒤 구간과 겹치지 않게 시각을 옮겼어요.');
      expect(
          EditSegmentMixin.adjustReasonFor(500, 3001, 1050, 3000,
              upperIsVideoEnd: true),
          '영상 길이에 맞춰 B를 옮겼어요.');
    });
  });

  group('알림', () {
    Future<void> pumpMessenger(WidgetTester tester) =>
        tester.pumpWidget(MaterialApp(
            scaffoldMessengerKey: scaffoldMessengerKey,
            home: const Scaffold()));

    testWidgets('하나뿐인 구간을 빼려 하면 알린다', (tester) async {
      await pumpMessenger(tester);
      host.initSegmentForms();
      host.removeSegment(0);
      await tester.pump();
      // 구간 화면과 같은 말이다(2026-12-03 하나로 맞춤).
      expect(find.text(lastSegmentDeleteBlockedMessage), findsOneWidget);
      expect(lastSegmentDeleteBlockedMessage, '마지막 구간은 지울 수 없어요.');
    });

    testWidgets('옮겼으면 이유를 알리고, 안 옮겼으면 알리지 않는다', (tester) async {
      await pumpMessenger(tester);
      host.ensureSegmentFormsLength(2);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
      host.validateSegmentAt(1);
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);

      host.segmentForms[1].startCtl.text = t(1500);
      host.validateSegmentAt(1);
      await tester.pump();
      expect(find.text('앞뒤 구간과 겹치지 않게 시각을 옮겼어요.'), findsOneWidget);
    });
  });

  // 자동 자막이 틀려서 손으로 고치는 사람(손님 눈 목록 32 '츠2', 12-26).
  group('나누기·합치기·되돌리기', () {
    List<String> texts() => [
          for (final f in host.segmentForms)
            [f.originalCtl.text, f.koCtl.text, f.pronCtl.text].join('/')
        ];
    void line(int i, int start, int end, String original, String ko) =>
        host.setSegmentAt(i,
            start: t(start), end: t(end), original: original, pron: '', ko: ko);

    setUp(() {
      host.ensureSegmentFormsLength(3);
      line(0, 0, 2000, 'One', '하나');
      line(1, 2000, 6000, 'Hello there. How are you?', '안녕. 잘 지내?');
      line(2, 6000, 8000, 'Three', '셋');
    });

    test('나누면 시각과 글이 두 줄이 되고, 되돌리면 한 줄이다', () {
      expect(host.canUndoSegments, isFalse);
      expect(host.splitSegment(1, 4000), 2);
      expect(ranges(), [
        (t(0), t(2000)),
        (t(2000), t(4000)),
        (t(4050), t(6000)),
        (t(6000), t(8000)),
      ]);
      expect(texts(),
          ['One/하나/', 'Hello there./안녕./', 'How are you?/잘 지내?/', 'Three/셋/']);

      expect(host.undoSegments(), 1);
      expect(ranges()[1], (t(2000), t(6000)));
      expect(texts()[1], 'Hello there. How are you?/안녕. 잘 지내?/');
      expect(host.segmentForms, hasLength(3));
      expect(host.canUndoSegments, isFalse);
    });

    test('구간 밖이나 끝자락에서는 나누지 않는다', () {
      for (final at in [0, 2000, 2049, 5901, 6000, 9000]) {
        expect(host.splitSegment(1, at), isNull, reason: '$at');
      }
      expect(host.splitSegment(7, 100), isNull);
      expect(host.segmentForms, hasLength(3));
      expect(host.canUndoSegments, isFalse);
    });

    test('합치면 앞의 시작과 뒤의 끝, 두 글이 이어진다', () {
      host.mergeWithNext(1);
      expect(ranges(), [(t(0), t(2000)), (t(2000), t(8000))]);
      expect(texts()[1], 'Hello there. How are you? Three/안녕. 잘 지내? 셋/');
      expect(host.undoSegments(), 1);
      expect(texts(), hasLength(3));
      host.mergeWithNext(2);
      expect(host.segmentForms, hasLength(3), reason: '마지막 줄 뒤에는 없다');
    });

    test('시각을 안 넣은 새 줄과 합치면 앞 줄의 끝을 둔다', () {
      host.addSegment();
      host.mergeWithNext(2);
      expect(ranges()[2], (t(6000), t(8000)));
    });

    test('지운 줄은 적은 글까지 제자리로 돌아온다. 여러 번도 된다', () {
      host.removeSegment(1);
      host.removeSegment(0);
      expect(texts(), ['Three/셋/']);
      expect(host.undoSegments(), 0);
      expect(host.undoSegments(), 1);
      expect(texts(),
          ['One/하나/', 'Hello there. How are you?/안녕. 잘 지내?/', 'Three/셋/']);
    });

    test('나눈 줄을 고친 뒤에는 되돌리지 않는다. 고친 글이 사라진다', () {
      host.removeSegment(0);
      host.splitSegment(0, 4000);
      host.segmentForms[1].originalCtl.text = 'How are you, Tom?';
      expect(host.canUndoSegments, isFalse);
      expect(host.undoSegments(), isNull);
      expect(texts()[1], 'How are you, Tom?/잘 지내?/');

      // 그다음에 지운 것은 되돌아온다. 그보다 앞의 일은 잊는다.
      host.removeSegment(2);
      expect(host.undoSegments(), 2);
      expect(host.canUndoSegments, isFalse);
    });

    test('자동 자막이 덮은 글은 되돌리고, 한 번 더 누르면 자막이 다시 나온다', () {
      const made = [
        SegmentInput(start: '00:01.000', end: '00:02.000', original: 'New'),
      ];
      host.replaceAllSegments(made);
      expect(texts(), ['New//']);
      expect(host.undoSegments(), 0);
      expect(texts(), hasLength(3));
      expect(host.undoSegments(), 0);
      expect(texts(), ['New//']);
    });

    test('빈 화면에 처음 만든 자막은 되돌릴 것이 없다', () {
      final fresh = _Host()..initSegmentForms();
      addTearDown(fresh.disposeSegmentForms);
      fresh.replaceAllSegments(const [
        SegmentInput(start: '00:01.000', end: '00:02.000', original: 'New'),
      ]);
      expect(fresh.canUndoSegments, isFalse);
    });
  });

  group('빠진 줄을 가운데에 넣기', () {
    setUp(() {
      host.ensureSegmentFormsLength(2);
      put(0, 0, 2000);
      put(1, 9000, 12000);
      host.addSegment();
      host.durationCtl.text = '12000';
    });

    test('새 줄은 시작 시각의 차례로 간다', () {
      final form = host.segmentForms[2];
      form.startCtl.text = t(6000);
      expect(host.segmentUnderNew(2), isNull);
      expect(host.placeNewSegment(2), 1);
      expect(host.segmentForms[1], same(form));
      form.endCtl.text = t(8000);
      host.validateSegmentAt(1);
      expect(
          ranges(), [(t(0), t(2000)), (t(6000), t(8000)), (t(9000), t(12000))]);
      expect(host.placeNewSegment(1), 1);
    });

    test('맨 뒤나 다른 줄 위면 자리를 옮기지 않는다', () {
      expect(host.placeNewSegment(2), 2);
      host.segmentForms[2].startCtl.text = t(1000);
      expect(host.segmentUnderNew(2), 0);
      host.segmentForms[2].startCtl.text = t(8950);
      expect(host.segmentUnderNew(2), 1);
    });

    // 손으로 적는 사람은 듣고 멈추고 '끝'만 찍으며 내려간다(손님 눈 목록 34 '디2').
    test('끝만 찍으면 시작은 앞 줄 바로 뒤다', () {
      final form = host.segmentForms[2];
      form.startCtl.text = '';
      form.endCtl.text = t(6000);
      host.fillNewSegmentStart(2);
      expect(form.startCtl.text, t(2050));

      // 더한 뒤에 앞 줄이 길어져 시작이 그 위에 놓여도 끝이 그 뒤면 맞춘다.
      put(0, 0, 3000);
      form.startCtl.text = t(2000);
      host.fillNewSegmentStart(2);
      expect(form.startCtl.text, t(3050));
    });

    test('넣은 시작은 그대로 두고, 끝이 없으면 아무것도 안 한다', () {
      final form = host.segmentForms[2];
      form.startCtl.text = t(4000);
      host.fillNewSegmentStart(2);
      expect(form.startCtl.text, t(4000));
      form.endCtl.text = t(6000);
      host.fillNewSegmentStart(2);
      expect(form.startCtl.text, t(4000));
      // 이미 자리가 있던 줄은 건드리지 않는다.
      host.segmentForms[1].startCtl.text = t(0);
      host.fillNewSegmentStart(1);
      expect(host.segmentForms[1].startCtl.text, t(0));
    });

    test('시각이 있던 줄은 숫자를 잘못 쳐도 차례가 안 바뀐다', () {
      host.segmentForms[0].startCtl.text = t(7000);
      expect(host.segmentUnderNew(0), isNull);
      expect(host.placeNewSegment(0), 0);
    });
  });

  // 글부터 다 적고 나중에 시각을 찍는 사람. 첫 줄에 시각을 넣자 아직 빈 둘째 줄
  // 뒤로 밀려 '구간 #2'가 됐다(12-26 에뮬레이터).
  test('빈 줄이 뒤에 있어도 첫 줄은 첫 줄이고, 차례로 찍으면 차례가 그대로다', () {
    final lines = _Host()..initSegmentForms();
    addTearDown(lines.disposeSegmentForms);
    lines.durationCtl.text = '12000';
    lines
      ..addSegment()
      ..addSegment();
    final forms = [...lines.segmentForms];
    for (final (i, end) in [3000, 6000, 9000].indexed) {
      forms[i].endCtl.text = t(end);
      lines.fillNewSegmentStart(i);
      expect(lines.segmentUnderNew(i), isNull);
      expect(lines.placeNewSegment(i), i);
      lines.validateSegmentAt(i);
    }
    expect(lines.segmentForms, forms);
    expect([
      for (final f in forms) (f.startCtl.text, f.endCtl.text)
    ], [
      (t(0), t(3000)),
      (t(3050), t(6000)),
      (t(6050), t(9000)),
    ]);
  });

  group('딱 붙은 줄(자동 자막)', () {
    testWidgets('틈만큼 움직인 것은 알리지 않는다', (tester) async {
      await tester.pumpWidget(MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey, home: const Scaffold()));
      host.ensureSegmentFormsLength(3);
      put(0, 0, 2000);
      put(1, 2000, 5000);
      put(2, 5000, 8000);
      host.segmentForms[1].endCtl.text = t(4500);
      host.validateSegmentAt(1);
      await tester.pump();
      expect(ranges()[1], (t(2050), t(4500)));
      expect(find.byType(SnackBar), findsNothing);
    });

    test('사이에 끼인 짧은 줄에서 터지지 않는다', () {
      host.ensureSegmentFormsLength(3);
      put(0, 0, 1000);
      put(1, 1000, 1120);
      put(2, 1120, 3000);
      expect(host.validateSegmentAt(1), isTrue);
      expect(ranges()[1], (t(1000), t(1120)));
    });
  });

  group('가장 짧은 틈(반복 291)', () {
    test('50ms이고, 세 곳(시작 끌기·끝 끌기·검사)이 같은 값을 쓴다', () {
      expect(minSegmentGapMs, 50);
      final code = File(
              'lib/features/content-studio/captioning/presentation/providers/mixins/edit_segment_mixin.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(RegExp(r'gapMs\s*=\s*\d').hasMatch(code), isFalse,
          reason: '틈을 숫자로 따로 적지 않는다');
      expect('const gapMs = minSegmentGapMs;'.allMatches(code), hasLength(3));
    });

    test('끌기와 검사가 같은 틈에서 멈춘다', () {
      host.ensureSegmentFormsLength(2);
      put(0, 1000, 2000);
      put(1, 3000, 4000);
      host.adjustSegmentStartConstrained(1, -5000);
      final dragged =
          TimecodeService.tryParseToMs(host.segmentForms[1].startCtl.text)!;
      put(1, 1500, 4000);
      host.validateSegmentAt(1);
      final validated =
          TimecodeService.tryParseToMs(host.segmentForms[1].startCtl.text)!;
      expect(dragged, 2000 + minSegmentGapMs);
      expect(validated, dragged);
    });
  });

  test('치우면 비운다', () {
    host.ensureSegmentFormsLength(2);
    host.disposeSegmentForms();
    expect(host.segmentForms, isEmpty);
  });
}
