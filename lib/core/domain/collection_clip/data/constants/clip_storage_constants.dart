// ============================================================================
// lib/core/collection_media/data/constants/clip_storage_constants.dart
// ============================================================================
//
// [역할]
// Clip 저장소 동기화 전반에서 공유하는 문자열 상수.
// 이 값들을 각 datasource/repository에서 따로 하드코딩하면 오탈자로 인한
// 가시성/동기화 버그가 재발하기 쉬우므로 반드시 이 상수를 통해서만 사용합니다.
//
// [레이어]
// Core > Collection Media > Data > Constants
// ============================================================================

class ClipStorageConstants {
  ClipStorageConstants._();

  static const String ownerScopeDevice = 'device';
  static const String ownerScopeAppAccount = 'app_account';
  static const String ownerScopeCloudAccount = 'cloud_account';

  static const String providerServer = 'server';
  static const String providerGoogleDrive = 'gdrive';

  static const String storageModeLocal = 'local';
  static const String storageModeServer = 'server';
  static const String storageModeGoogleDrive = 'gdrive';

  /// 클립을 둘 수 있는 자리 전부(정리 잡 반복 328).
  ///
  /// 전에는 보관함 화면(받은 자리가 아는 자리인지)과 클립 만들기(폴더 이름
  /// 모으기)가 저마다 셋을 늘어놓았다. 자리가 늘 때 한 곳만 고치면 그 자리로
  /// 가라는 주소가 조용히 기기 탭으로 열리거나, 그 자리의 폴더가 고르기 창에
  /// 안 뜬다.
  static const List<String> allStorageModes = [
    storageModeLocal,
    storageModeServer,
    storageModeGoogleDrive,
  ];

  /// 서버 메타 문서에 적는 **이 기기 클립의 id** 칸(정리 잡 반복 160).
  ///
  /// 쓰는 쪽이 둘이고(클라우드 메타 저장, 서버로 옮기기) 읽는 쪽이 하나다
  /// (`cleanupLegacyLibraryClipDocs`가 이 칸으로 **같은 클립의 옛 메타 문서**를
  /// 찾아 지운다). 이름이 어긋나면 옛 문서를 못 찾아 같은 클립의 메타가
  /// 겹겹이 쌓인다 - 복원할 때 같은 클립이 여러 번 나온다.
  ///
  /// 기기마다 1번부터 매겨 **다른 기기의 다른 클립과 겹친다.** 이 칸만 보고 같은
  /// 클립이라 여기면 안 된다.
  static const String localIdField = 'localId';
}
