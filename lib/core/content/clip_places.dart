import 'dart:convert';

import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 클립마다 보던 자리를 이 기기에 적어 둔다(손님 눈 목록 40 '자3', 12-26).
///
/// 전에는 두 번째 줄을 연습하다 나가면, '최근 본 클립'에서 다시 열어도 늘 첫
/// 줄이었다. 어디까지 봤는지는 손님이 외워야 했다.
///
/// 어디서 이을지(줄 처음, 다 봤으면 처음부터)는 열 때 `resumePoint`가 정한다.
/// 여기에는 멈춘 자리만 그대로 적는다. 클립 번호는 이 기기 것이라 백업에는 담지
/// 않는다.
abstract final class ClipPlaces {
  static const _key = 'parrokit.clip.places.v1.device';

  /// 이만큼만 기억한다. 넘으면 오래 안 본 것부터 잊는다.
  static const keep = 100;

  /// [length]는 클립 길이. 모르면(소리로 이어 듣던 중) 적어 둔 것을 그대로 쓴다.
  static Future<void> save(int clipId, Duration place,
      {Duration? length}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      final before = all.remove('$clipId');
      all['$clipId'] = [
        place.inMilliseconds,
        length?.inMilliseconds ?? before?[1] ?? 0,
      ];
      while (all.length > keep) {
        all.remove(all.keys.first);
      }
      await prefs.setString(_key, jsonEncode(all));
    } catch (error) {
      AppLogger.w('[ClipPlaces] 보던 자리를 적지 못했어요: $error');
    }
  }

  /// 보던 자리. 없으면 null. [length]가 적어 둔 것과 다르면 다른 클립이다 -
  /// 백업 파일을 불러오면 같은 번호를 다른 클립이 쓰기도 한다.
  static Future<Duration?> of(int clipId, {required Duration length}) async {
    try {
      final found = _read(await SharedPreferences.getInstance())['$clipId'];
      if (found == null) return null;
      if (found[1] != 0 && found[1] != length.inMilliseconds) return null;
      return Duration(milliseconds: found[0]);
    } catch (error) {
      AppLogger.w('[ClipPlaces] 보던 자리를 읽지 못했어요: $error');
      return null;
    }
  }

  static Map<String, List<int>> _read(SharedPreferences prefs) {
    final text = prefs.getString(_key);
    if (text == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(text) as Map<String, dynamic>).entries)
          key: [(value as List)[0] as int, value[1] as int],
      };
    } catch (_) {
      return {}; // 깨진 글이면 처음부터 다시 적는다.
    }
  }
}
