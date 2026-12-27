import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/data/local/app_database.dart';

/// 클립이 다 빠진 콜렉션을 치운다(정리 잡 반복 102).
///
/// 클립을 다른 콜렉션으로 옮기거나 지우면 **빈 콜렉션이 남는다.** 그 자리를
/// 비워 두면 목록에 빈 칸이 쌓이고, 원격(서버·클라우드)에도 그대로 남는다.
///
/// 전에는 이 여덟 줄이 **세 파일에 똑같이** 적혀 있었다
/// (`clip_repository_impl`, `clip_migration_repository_impl`,
/// `clip_remote_library_sync_datasource`). 부르는 자리는 일곱 군데였다.
/// **콜렉션을 지우는 코드라, 한 곳만 달라지면 어떤 길로 옮겼는지에 따라
/// 빈 콜렉션이 남거나 원격만 지워진다.**
///
/// 편집에서 폴더를 바꿔 옮기는 것은 여기에 맡기지 않는다. 사람이 만든 폴더라
/// 비어도 남긴다(`updateMedia`).
///
/// 비어 있지 않으면 아무것도 하지 않는다. 이 검사가 있어야 원격
/// [LibraryEntitySyncCoordinator.deleteCollection]을 헛되이 부르지 않는다
/// (`collectionsDao.pruneIfEmpty`는 로컬에서 다시 한 번 센다).
Future<void> pruneCollectionIfEmpty({
  required AppDatabase db,
  required LibraryEntitySyncCoordinator libraryEntitySyncCoordinator,
  required int collectionId,
}) async {
  final remainingClips = await (db.select(db.clips)
        ..where((c) => c.collectionId.equals(collectionId)))
      .get();
  if (remainingClips.isNotEmpty) return;

  await libraryEntitySyncCoordinator.deleteCollection(collectionId);
  await db.collectionsDao.pruneIfEmpty(collectionId);
}
