import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

/// 옛 한국어 글자표(CP949)로 적힌 글을 기기가 읽게 한다.
///
/// 오래된 smi·srt 파일은 거의 이것으로 적혀 있는데 다트에는 이 글자표가 없다.
const koreanTextChannel = MethodChannel('parrokit/korean_text');

/// 자막 파일은 두 시간짜리 영화도 1MB가 안 된다. 잘못 고른 영상을 통째로 읽지
/// 않는다.
const _maxBytes = 5 * 1024 * 1024;

/// 자막 파일을 골라 글로 읽는다. 고르지 않고 닫았으면 null, 읽을 수 없는
/// 파일이면 [FormatException].
///
/// 확장자로 거르지 않는다. 안드로이드는 smi가 무엇인지 몰라서 회색으로 꺼 둔다.
Future<String?> pickSubtitleText() async {
  final picked = await FilePicker.platform.pickFiles();
  final path = picked?.files.single.path;
  if (path == null) return null;
  final file = File(path);
  if (await file.length() > _maxBytes) {
    throw const FormatException('too large');
  }
  final text = await decodeSubtitle(await file.readAsBytes());
  if (text == null) throw const FormatException('unknown encoding');
  return text;
}

/// 글자표를 알아내 [bytes]를 글로 바꾼다. 모르겠으면 null.
Future<String?> decodeSubtitle(Uint8List bytes) async {
  if (bytes.length >= 2) {
    final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
    if (little || bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
      ]);
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {/* 옛 글자표다. */}
  if (_looksKorean(bytes)) {
    try {
      return await koreanTextChannel.invokeMethod<String>('decode', bytes);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
  final wide = bytes.where((b) => b >= 0x80).length;
  // 영어 자막의 둥근 따옴표(’)나 é 몇 개는 서유럽 글자표다. 그보다 많으면 일본어나
  // 중국어의 옛 글자표라 깨진 글이 된다.
  return wide * 5 > bytes.length ? null : _latin(bytes);
}

/// 한글 완성형의 자리에 놓인 글자가 거의 다인지.
bool _looksKorean(Uint8List bytes) {
  var wide = 0, hangul = 0;
  for (var i = 0; i < bytes.length; i++) {
    if (bytes[i] < 0x80) continue;
    wide++;
    if (i + 1 >= bytes.length || bytes[i + 1] < 0x41) continue;
    if (bytes[i] >= 0xB0 && bytes[i] <= 0xC8 && bytes[i + 1] >= 0xA1) hangul++;
    i++;
  }
  return hangul * 10 >= wide * 7 && hangul > 0;
}

String _latin(Uint8List bytes) => String.fromCharCodes([
      for (final b in bytes)
        b >= 0x80 && b <= 0x9F ? _windows1252.codeUnitAt(b - 0x80) : b,
    ]);

/// 0x80~0x9F. 안 쓰는 자리는 빈칸으로 둔다.
const _windows1252 = '€ ‚ƒ„…†‡ˆ‰Š‹Œ Ž  ‘’“”•–—˜™š›œ žŸ';
