// ============================================================================
// lib/features/content-studio/captioning/presentation/providers/mixins/edit_autocomplete_mixin.dart
// ============================================================================
//
// [역할]
// 자동완성 데이터 로드 mixin.
// 컬렉션 이름 목록 로드.
//
// [레이어]
// Presentation Layer > Provider > Mixin
// ============================================================================

import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';

/// 자동완성 데이터 로드 mixin.
mixin EditAutocompleteMixin on ChangeNotifier {
  /// 그 위치의 폴더 이름. 보관함에 보이는 폴더만 온다(다른 계정의 것은 빠진다).
  Future<Iterable<String>> folderNamesIn(String storageMode);

  /// 알림은 provider의 [showToast]로 낸다(정리 잡 반복 489). 전에는 이 mixin만
  /// 전역 showToast를 바로 불러, 같은 provider 안에서 알리는 길이 둘이었다 -
  /// provider 쪽 알림은 테스트가 잡는데 이 mixin의 알림은 못 잡았다.
  void showToast(String msg);

  // ─────────────────────────────────────────────────────────────────
  // 상태
  // ─────────────────────────────────────────────────────────────────
  List<String> allCollectionNames = [];

  // ─────────────────────────────────────────────────────────────────
  // 데이터 로드
  // ─────────────────────────────────────────────────────────────────

  /// 폴더 고르기 창에 띄울 이름을 읽는다.
  Future<void> loadCollectionNames() async {
    try {
      // 보관함은 위치가 달라도 이름이 같으면 한 폴더로 보여준다. 폴더 고르기도
      // 모든 위치의 폴더 이름을 보여준다. 고르면 로컬 컬렉션이 같은 이름으로
      // 생겨 보관함에서 한 폴더로 합쳐진다.
      final names = <String>{
        for (final mode in ClipStorageConstants.allStorageModes)
          ...await folderNamesIn(mode),
      };
      allCollectionNames = names.toList()..sort();
      notifyListeners();
    } catch (e, st) {
      // 폴더 목록은 고르기 창을 채울 뿐이라, 실패해도 새 폴더는 만들 수 있다.
      AppLogger.e('폴더 목록 불러오기 실패', error: e, stackTrace: st);
      showToast('폴더 목록을 불러오지 못했어요. 새 폴더는 만들 수 있어요.');
    }
  }
}
