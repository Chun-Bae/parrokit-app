import 'dart:async';

// 사용자가 파일 고르기·저장을 그만둔 것(5차 362).
//
// 전에는 이것도 Exception으로 던져서 '안 됐어요 / 불러오지 못했어요' 빨간
// 화면이 떴다. 사용자가 스스로 그만둔 것은 실패가 아니라서, 따로 알아보고
// 창을 처음 단계로 돌려놓는다.
class BackupCancelled implements Exception {
  const BackupCancelled();

  @override
  String toString() => 'BackupCancelled';
}

/// 도는 백업·불러오기를 그만두게 하는 것(12-29).
///
/// 창의 '그만두기'가 [ask]를 부르고, 일하는 쪽은 멈춰도 되는 자리마다 [check]를
/// 부른다. 전에는 영상이 많아 몇 분이 걸려도 그만둘 길이 없었다.
class BackupStop {
  final _asked = Completer<void>();

  Future<void> get whenAsked => _asked.future;

  void ask() {
    if (!_asked.isCompleted) _asked.complete();
  }

  void check() {
    if (_asked.isCompleted) throw const BackupCancelled();
  }
}

/// 백업 파일을 저장하려 한 결과.
enum BackupSaveResult {
  /// 저장했다.
  saved,

  /// 사용자가 저장 창을 닫았다.
  cancelled,

  /// 저장하다 실패했다.
  failed,

  /// 폰 저장 공간이 모자라 못 저장했다('마3', 12-26).
  diskFull,
}
