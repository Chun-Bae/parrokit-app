import 'package:shared_preferences/shared_preferences.dart';

/// 카드 짝 맞추기의 가장 빠른 기록(초)을 기기에 적어 둔다(2026-12-11).
///
/// 계정·언어·짝 수마다 따로다. 짝 수가 다르면 걸리는 시간이 달라 견줄 수 없다.
/// 이 기기에만 둔다 - 다른 기기로 옮겨 가지 않는다. 읽거나 적지 못해도 게임은
/// 그대로 된다.
class WordMatchRecordStore {
  const WordMatchRecordStore._();

  static String keyOf({
    required String accountId,
    required String language,
    required int pairs,
  }) =>
      'word_match_best:$accountId:$language:$pairs';

  /// 적어 둔 가장 빠른 기록(초). 없거나 못 읽으면 null.
  static Future<int?> load({
    required String accountId,
    required String language,
    required int pairs,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seconds = prefs.getInt(
          keyOf(accountId: accountId, language: language, pairs: pairs));
      return seconds != null && seconds >= 0 ? seconds : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required String accountId,
    required String language,
    required int pairs,
    required int seconds,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
          keyOf(accountId: accountId, language: language, pairs: pairs),
          seconds);
    } catch (_) {
      // 못 적어도 이번 판의 결과는 그대로 보인다.
    }
  }
}
