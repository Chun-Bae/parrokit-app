import 'dart:io';
import 'dart:typed_data';

import 'package:parrokit/core/shared/utils/write_whole_file.dart';

/// 사진 파일에서 찍은 곳·기기·시각 같은 숨은 정보를 뺀다.
///
/// 사진 고르기는 원본의 숨은 정보(EXIF)를 줄인 사진에도 그대로 옮긴다. 아이폰
/// 사진에는 찍은 곳의 위도·경도가 들어 있어, 커뮤니티 글이나 프로필에 올리면
/// 누구나 그 사진 파일에서 집 위치를 읽을 수 있었다(손님 눈 목록 43 '커3',
/// 12-27). 사진이 돌아가 보이지 않게 방향만 남긴다.
///
/// JPEG와 PNG만 다룬다. 사진 고르기는 다른 꼴도 이 둘로 바꿔 준다(움직이는 GIF
/// 제외). 읽을 수 없는 파일은 그대로 돌려준다.
Uint8List withoutPhotoMetadata(Uint8List bytes) {
  try {
    if (bytes.length > 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return _cleanJpeg(bytes);
    }
    if (bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50) {
      return _cleanPng(bytes);
    }
  } on RangeError {
    // 깨진 사진이다. 건드리지 않는다.
  }
  return bytes;
}

/// [photo]에서 숨은 정보를 뺀 파일로 [use]를 부르고, 끝나면 그 파일을 치운다.
Future<T> withCleanPhoto<T>(File photo, Future<T> Function(File) use) async {
  final bytes = await photo.readAsBytes();
  final clean = withoutPhotoMetadata(bytes);
  if (identical(bytes, clean)) return use(photo);
  final file = File('${photo.path}.clean');
  try {
    await file.writeAsBytes(clean, flush: true);
    return await use(file);
  } finally {
    await deleteFileQuietly(file);
  }
}

Uint8List _cleanJpeg(Uint8List b) {
  final out = BytesBuilder(copy: false)..add(b.sublist(0, 2));
  var i = 2;
  while (true) {
    if (b[i] != 0xFF) return b;
    final marker = b[i + 1];
    if (marker == 0xFF) {
      i++;
      continue;
    }
    // 사진의 끝. 뒤에 붙은 다른 사진(미리 보기 등)에도 위치가 들어 있어 버린다.
    if (marker == 0xD9) {
      out.add(b.sublist(i, i + 2));
      return out.takeBytes();
    }
    final end = i + 2 + (b[i + 2] << 8 | b[i + 3]);
    final segment = Uint8List.sublistView(b, i, end);
    if (marker == 0xE1) {
      final orientation = _orientation(segment);
      if (orientation != null && orientation != 1) {
        out.add(_orientationOnly(orientation));
      }
    } else if (_keepsJpegSegment(marker, segment)) {
      out.add(segment);
    }
    i = end;
    // 그림 자료(SOS) 뒤는 길이가 적혀 있지 않다. 다음 표시까지 그대로 옮긴다.
    if (marker == 0xDA) {
      final start = i;
      while (i + 1 < b.length &&
          (b[i] != 0xFF ||
              b[i + 1] == 0 ||
              (b[i + 1] >= 0xD0 && b[i + 1] <= 0xD7))) {
        i++;
      }
      // 끝이 잘린 사진. 있는 데까지만 옮긴다.
      if (i + 1 >= b.length) {
        out.add(Uint8List.sublistView(b, start));
        return out.takeBytes();
      }
      out.add(Uint8List.sublistView(b, start, i));
    }
  }
}

/// 그림을 그리는 데 드는 것만 남긴다. 색 정보(ICC·Adobe)를 빼면 색이 달라진다.
bool _keepsJpegSegment(int marker, Uint8List segment) {
  if (marker == 0xFE) return false; // 글로 된 메모
  if (marker < 0xE0 || marker > 0xEF) return true;
  return switch (marker) {
    0xE0 || 0xEE => true,
    0xE2 => String.fromCharCodes(segment.skip(4).take(11)) == 'ICC_PROFILE',
    _ => false,
  };
}

/// EXIF에 적힌 방향(1~8). EXIF가 아니거나 적혀 있지 않으면 null.
int? _orientation(Uint8List segment) {
  if (String.fromCharCodes(segment.skip(4).take(4)) != 'Exif') return null;
  try {
    final tiff = ByteData.sublistView(segment, 10);
    final endian = tiff.getUint8(0) == 0x49 ? Endian.little : Endian.big;
    final ifd = tiff.getUint32(4, endian);
    final count = tiff.getUint16(ifd, endian);
    for (var n = 0; n < count; n++) {
      final entry = ifd + 2 + n * 12;
      if (tiff.getUint16(entry, endian) != 0x0112) continue;
      final value = tiff.getUint16(entry + 8, endian);
      return value >= 1 && value <= 8 ? value : null;
    }
  } on RangeError {
    // 깨진 EXIF. 방향을 모른다.
  }
  return null;
}

/// 방향 하나만 적은 EXIF.
Uint8List _orientationOnly(int orientation) => Uint8List.fromList([
      0xFF, 0xE1, 0, 34, // 표시와 길이
      0x45, 0x78, 0x69, 0x66, 0, 0, // Exif
      0x4D, 0x4D, 0, 0x2A, 0, 0, 0, 8,
      0, 1, // 적힌 것 하나
      0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0,
      0, 0, 0, 0,
    ]);

Uint8List _cleanPng(Uint8List b) {
  final view = ByteData.sublistView(b);
  final out = BytesBuilder(copy: false)..add(b.sublist(0, 8));
  var i = 8;
  while (i < b.length) {
    final end = i + 12 + view.getUint32(i);
    final type = String.fromCharCodes(b, i + 4, i + 8);
    if (!const {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'}.contains(type)) {
      out.add(Uint8List.sublistView(b, i, end));
    }
    i = end;
    if (type == 'IEND') break;
  }
  return out.takeBytes();
}
