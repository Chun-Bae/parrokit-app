// 클립이 어디에 있는지 적는 말.
//
// 전에는 저장 '위치' 이름('기기'·'서버'·'Google Drive')을 그대로 썼다. 앞으로
// 저장 위치는 사용자가 고르는 것이 아니라 구독이 정하므로, 위치가 아니라
// **상태**로 적는다: 백업이 됐는지, 이 기기에만 있는지(5차).
//
// Google Drive는 더 쓰지 않지만 예전에 올린 클립이 남아 있을 수 있어 그때까지
// 따로 적는다.

import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';

/// [onDevice]가 false면 서버에는 있는데 이 기기로 아직 안 받은 것이다. 전에는
/// 이것도 '백업됨'이라, 인터넷이 없으면 안 열린다는 것을 열어 봐야 알았다.
String? storageStateLabel(String storageMode, {bool onDevice = true}) {
  if (storageMode == ClipStorageConstants.storageModeLocal) {
    return '이 기기에만';
  }
  if (storageMode == ClipStorageConstants.storageModeServer) {
    return onDevice ? '백업됨' : '서버에만';
  }
  if (storageMode == ClipStorageConstants.storageModeGoogleDrive) {
    return 'Drive에 있음';
  }
  return null;
}
