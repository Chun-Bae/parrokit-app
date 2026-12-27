// 올리기 전에 사진에서 찍은 곳을 뺀다(손님 눈 목록 43 '커3').
//
// 틀리면 커뮤니티 글·프로필 사진에서 집 위치를 읽을 수 있거나, 거꾸로 사진이
// 돌아가 보이거나 깨진다.
//
// 실행: flutter test test/core/shared/utils/photo_metadata_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/photo_metadata.dart';

/// 표시 [marker]와 길이를 붙인 JPEG 조각.
List<int> _segment(int marker, List<int> body) => [
      0xFF, marker, //
      (body.length + 2) >> 8, (body.length + 2) & 0xFF, ...body,
    ];

/// 방향과 찍은 곳(위도 37도)을 적은 EXIF.
List<int> _exif({required int orientation, bool little = false}) {
  final tiff = ByteData(8 + 2 + 24 + 4 + 2 + 24 + 4 + 24);
  final e = little ? Endian.little : Endian.big;
  tiff.setUint16(0, little ? 0x4949 : 0x4D4D);
  tiff.setUint16(2, 42, e);
  tiff.setUint32(4, 8, e);
  tiff.setUint16(8, 2, e);
  void entry(int at, int tag, int type, int count) {
    tiff.setUint16(at, tag, e);
    tiff.setUint16(at + 2, type, e);
    tiff.setUint32(at + 4, count, e);
  }

  entry(10, 0x8769, 4, 1);
  tiff.setUint32(18, 0, e);
  entry(22, 0x0112, 3, 1);
  tiff.setUint16(30, orientation, e);
  return _segment(0xE1, [
    ...ascii.encode('Exif'),
    0,
    0,
    ...tiff.buffer.asUint8List(),
    ...ascii.encode('GPS 37.5665,126.9780'),
  ]);
}

/// 4×2 회색 JPEG(메모 하나가 들어 있다).
final _raw = base64Decode(
    '/9j/4AAQSkZJRgABAgAAAQABAAD//gAQTGF2YzYxLjE5LjEwMQD/2wBDAAg+Pkk+SVVVVVVV'
    'VWRdZGhoaGRkZGRoaGhwcHCDg4NwcHBoaHBwfHyDg4+Tj4eHg4eTk5ubm7q6srLZ2eD/////'
    'xABLAAEBAAAAAAAAAAAAAAAAAAAABgEBAAAAAAAAAAAAAAAAAAAAABABAAAAAAAAAAAAAAAA'
    'AAAAABEBAAAAAAAAAAAAAAAAAAAAAP/AABEIAAIABAMBEgACEgADEgD/2gAMAwEAAhEDEQA/'
    'AIsAH//Z');

/// 뺄 것이 없는 JPEG.
final _jpeg = withoutPhotoMetadata(_raw);

Uint8List _with(List<int> segments, {List<int> after = const []}) =>
    Uint8List.fromList(
        [..._jpeg.take(2), ...segments, ..._jpeg.skip(2), ...after]);

bool _has(List<int> bytes, String text) => latin1.decode(bytes).contains(text);

void main() {
  test('찍은 곳과 메모는 빼고 그림 자료는 그대로 둔다', () {
    final out = withoutPhotoMetadata(_with([
      ..._exif(orientation: 1),
      ..._segment(0xE1, ascii.encode('http://ns.adobe.com/xap/1.0/ GPS')),
      ..._segment(0xED, ascii.encode('Photoshop City Seoul')),
      ..._segment(0xFE, ascii.encode('memo')),
    ]));
    expect(out, _jpeg);
  });

  test('돌아간 사진은 방향만 남긴다', () {
    for (final little in [false, true]) {
      final out =
          withoutPhotoMetadata(_with(_exif(orientation: 6, little: little)));
      expect(_has(out, 'GPS'), isFalse);
      expect(_has(out, 'Exif'), isTrue);
      // 뺀 결과를 다시 넣어도 같다: 남긴 방향을 우리가 다시 읽을 수 있다.
      expect(withoutPhotoMetadata(out), out);
      expect(out.length, _jpeg.length + 36);
    }
  });

  test('색 정보는 남기고, 사진 끝 뒤에 붙은 다른 사진은 버린다', () {
    final icc = _segment(0xE2, ascii.encode('ICC_PROFILE\u0000color'));
    final out = withoutPhotoMetadata(_with(
      [...icc, ..._segment(0xE2, ascii.encode('MPF\u0000'))],
      after: _exif(orientation: 1),
    ));
    expect(_has(out, 'color'), isTrue);
    expect(_has(out, 'MPF'), isFalse);
    expect(_has(out, 'GPS'), isFalse);
    expect(out.length, _jpeg.length + icc.length);
  });

  test('끝이 잘린 사진도 찍은 곳은 뺀다', () {
    final whole = _with(_exif(orientation: 1));
    final out =
        withoutPhotoMetadata(Uint8List.sublistView(whole, 0, whole.length - 4));
    expect(_has(out, 'GPS'), isFalse);
    expect(out, _jpeg.sublist(0, _jpeg.length - 4));
  });

  test('PNG는 글 조각과 EXIF만 뺀다', () {
    List<int> chunk(String type, List<int> body) => [
          0, 0, 0, body.length, //
          ...ascii.encode(type), ...body, 0, 0, 0, 0,
        ];
    const head = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    final out = withoutPhotoMetadata(Uint8List.fromList([
      ...head,
      ...chunk('IHDR', [1]),
      ...chunk('eXIf', ascii.encode('GPS')),
      ...chunk('tEXt', ascii.encode('GPS')),
      ...chunk('IDAT', [2]),
      ...chunk('IEND', []),
    ]));
    expect(out, [
      ...head,
      ...chunk('IHDR', [1]),
      ...chunk('IDAT', [2]),
      ...chunk('IEND', []),
    ]);
  });

  test('사진이 아니거나 못 읽는 것은 그대로 둔다', () {
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList([1, 2, 3]),
      Uint8List.fromList(ascii.encode('GIF89a............')),
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE1, 0xFF, 0xFF]),
    ]) {
      expect(withoutPhotoMetadata(bytes), bytes);
    }
  });

  testWidgets('뺀 사진이 그대로 열린다', (tester) async {
    await tester.runAsync(() async {
      final out = withoutPhotoMetadata(_with(_exif(orientation: 6)));
      final codec = await ui.instantiateImageCodec(out);
      final frame = await codec.getNextFrame();
      // 6은 옆으로 돌리라는 뜻이다. 돌아간 채로 열리면 방향이 살아 있다.
      expect((frame.image.width, frame.image.height), (2, 4));
    });
  });

  test('치운 파일로 올리고, 끝나면(실패해도) 그 파일을 지운다', () async {
    final dir = await Directory.systemTemp.createTemp('photo_metadata');
    addTearDown(() => dir.delete(recursive: true));
    final photo = File('${dir.path}/p.jpg')
      ..writeAsBytesSync(_with(_exif(orientation: 1)));

    final sent = await withCleanPhoto(photo, (file) => file.readAsBytes());
    expect(sent, _jpeg);
    await expectLater(
        withCleanPhoto(photo, (_) async => throw StateError('끊김')),
        throwsStateError);
    expect(dir.listSync().map((f) => f.path), [photo.path]);
  });
}
