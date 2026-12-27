import 'package:parrokit/core/shared/widgets/storage_usage_card.dart';
import 'package:parrokit/features/collection/shared/drive_disconnect.dart';
// ============================================================================
// lib/features/settings/more/presentation/sections/remote_storage_section.dart
// ============================================================================
//
// [역할]
// 서버와 개인 Cloud의 원격 저장 상태를 보여주는 섹션.
// ============================================================================

import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:parrokit/core/shared/utils/format_bytes.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/collection/shared/storage_segment_bar.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_quota.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';

/// 임시 파일을 다 지웠을 때.
const String cacheClearedMessage = '임시 파일을 정리했어요.';

/// 쓰는 중인 것이 남았을 때. 무엇도 안 지워졌는데 '정리했어요'만 뜨면
/// 용량이 그대로인 것을 보고 고장으로 여긴다(5차 566).
const String cacheClearPartialMessage = '쓰는 중인 파일은 남겨 뒀어요.';

/// 로컬·서버·Google Drive 저장 용량과 Drive 연동 버튼. 더보기 데이터 카드의
/// "저장 용량 · Google Drive" 줄을 누르면 시트로 열린다.
class RemoteStorageDetails extends StatefulWidget {
  const RemoteStorageDetails({super.key, this.presenter, this.readCacheBytes});

  /// 테스트에서 구독 화면 대신 쓸 것. 비우면 빌드에 맞는 것을 고른다.
  final PaywallPresenter? presenter;

  /// 임시 파일 크기를 읽는 방법. 테스트에서 갈아 끼운다.
  final Future<int> Function()? readCacheBytes;

  @override
  State<RemoteStorageDetails> createState() => _RemoteStorageDetailsState();
}

class _RemoteStorageDetailsState extends State<RemoteStorageDetails> {
  /// 임시 파일이 차지하는 양. 아직 못 읽었으면 null.
  ///
  /// 잰 값은 CacheService가 들고 있다. 더보기의 '임시 파일' 칸과 같은
  /// 값이어야 한다(5차 565). 각자 재던 때는 그 사이에 임시 파일이 늘면
  /// 한 화면에서 '34 MB'와 '38 MB'가 같이 보였다.
  int? _cacheBytes;

  /// 임시 파일을 지우는 중.
  bool _clearing = false;

  /// 정리했는데 쓰는 중인 파일이 남았는지. 그때는 숫자가 0이 되지 않아 고장으로
  /// 보인다. 알림은 이 창 뒤에 깔려 안 보이므로(에뮬레이터에서 봄, 12-28) 기기
  /// 칸의 설명 자리에 적는다.
  bool _leftSome = false;

  @override
  void initState() {
    super.initState();
    CacheService.instance.sizeBytes.addListener(_onCacheSizeChanged);
    _cacheBytes = CacheService.instance.sizeBytes.value;
    _loadCacheBytes();
  }

  void _onCacheSizeChanged() {
    if (mounted) {
      setState(() => _cacheBytes = CacheService.instance.sizeBytes.value);
    }
  }

  @override
  void dispose() {
    CacheService.instance.sizeBytes.removeListener(_onCacheSizeChanged);
    super.dispose();
  }

  Future<void> _loadCacheBytes() async {
    final read = widget.readCacheBytes ?? CacheService.instance.getCacheSize;
    final bytes = await read();
    if (!mounted) return;
    setState(() => _cacheBytes = bytes);
  }

  /// 임시 파일을 지운다. 묻고 나서 지운다.
  ///
  /// 전에는 더보기 데이터 칸의 '임시 파일' 칸이 했다. 같은 숫자가 이 창에도
  /// 있어 이리로 모았다(군더더기 덜기, 12-28).
  Future<void> _clearCache() async {
    final theme = Theme.of(context);
    final size = _cacheBytes == null ? '' : formatBytes(_cacheBytes!);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('임시 파일 정리'),
        content: Text(
          '앱이 잠깐 보관해 둔 파일을 지워요. 쓰는 동안 다시 생길 수 있어요.\n\n정리할 용량: $size',
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const ValueKey('clear-cache-confirm'),
            onPressed: () => Navigator.pop(context, true),
            // 제목·완료 안내('정리했어요')와 같은 말로(5차). 예전 '삭제'.
            child: const Text('정리'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    // UX: 너무 빨리 끝나면 어색하므로 최소 지연
    await Future.delayed(const Duration(milliseconds: 500));
    // 지운 뒤 남은 양을 그대로 돌려준다. 안에서 이미 다시 쟀다.
    final left = await CacheService.instance.clearCache();
    if (!mounted) return;
    setState(() {
      _clearing = false;
      _leftSome = left > 0;
    });
    // 다 못 지웠는데 '정리했어요'만 띄우면, 용량이 그대로인 것을 보고
    // 고장으로 여긴다(5차 566).
    showToast(left > 0 ? cacheClearPartialMessage : cacheClearedMessage);
  }

  /// 받아 둔 영상 목록으로 간다. 이 칸이 시트 안에 있으면 시트를 먼저 닫는다.
  void _openCachedVideos(BuildContext context) {
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
    router.pushNamed(AppRoutes.storageCacheManagement);
  }

  Widget _buildDriveUsageCard(BuildContext context) {
    final clipProvider = context.watch<ClipProvider>();
    final driveUsed = clipProvider.googleDriveUsedBytes;
    final parrokitUsed = clipProvider.cloudStorageUsedBytes;
    final cloudQuota = clipProvider.cloudStorageQuotaBytes;
    final hasQuota = cloudQuota != null && cloudQuota > 0;
    final isBusy = clipProvider.isGoogleDriveLinking;
    final usage = DriveUsage(
      driveUsedBytes: driveUsed,
      parrokitUsedBytes: parrokitUsed,
      quotaBytes: cloudQuota,
    );
    final otherUsed = usage.otherBytes;
    final remaining = usage.remainingBytes;

    final cs = Theme.of(context).colorScheme;
    final segments = usage.segments(cs);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.drive_folder_upload_rounded,
                size: 18,
                color: cs.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Google Drive (더 쓰지 않아요)',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                ),
              ),
              TextButton(
                key: const ValueKey('disconnect-google-drive'),
                onPressed: isBusy
                    ? null
                    : () => confirmAndDisconnectGoogleDrive(context),
                child: const Text(driveDisconnectConfirmLabel),
              ),
            ],
          ),
          const SizedBox(height: 10),
          StorageSegmentBar(segments: segments),
          const SizedBox(height: 8),
          Text(
            hasQuota
                ? '여기 있던 클립은 연동을 해제하면 기기로 옮겨요. Drive 전체에서 Parrokit 폴더 몫만 보여 줘요.'
                : '여기 있던 클립은 연동을 해제하면 기기로 옮겨요. Drive 전체 사용량은 못 가져와 Parrokit 폴더 몫만 보여 줘요.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              storageLegendChip(
                context,
                label: 'Parrokit ${formatBytes(parrokitUsed)}',
                color: cs.primary,
              ),
              storageLegendChip(
                context,
                label: '기타 파일 ${formatBytes(otherUsed)}',
                color: cs.surfaceContainerHigh,
              ),
              if (hasQuota)
                storageLegendChip(
                  context,
                  label: '남은 공간 ${formatBytes(remaining)}',
                  color: cs.surfaceContainerHighest,
                ),
            ],
          ),
          // 가득 참 경고는 뺐다(5차). 이제 Drive에 새로 올리지 않으므로
          // '새 클립을 올릴 수 없어요'는 맞지 않는 말이다.
        ],
      ),
    );
  }

  /// 구독 화면으로 간다. 이 칸이 시트 안에 있으면 시트를 먼저 닫는다(5차).
  ///
  /// 구독 화면이 안 열릴 때 그 까닭('아직 구독 상품을 준비하는 중이에요' 등)은
  /// 토스트로 알린다. 토스트는 화면의 Scaffold가 그리는 SnackBar라서, 시트가
  /// 떠 있으면 시트 뒤 맨 아래에 그려져 보이지 않는다. 저장 용량 시트에서
  /// 눌러 보니 아무 일도 안 일어난 것처럼 보였다 - 로그에만 남았다.
  void _openSubscription(BuildContext context) {
    final presenter = widget.presenter ?? resolvePaywallPresenter();
    final navigator = Navigator.of(context);
    // 시트가 아니라 화면에 바로 박혀 있으면 닫을 것이 없다.
    if (!navigator.canPop()) {
      presenter.show(context);
      return;
    }
    navigator.pop();
    // 이 칸의 context는 방금 죽었다. 살아 있는 쪽으로 연다.
    final root = rootNavigatorKey.currentContext;
    if (root == null) return;
    presenter.show(root);
  }

  @override
  Widget build(BuildContext context) {
    final clipProvider = context.watch<ClipProvider>();
    final subscription = context.watch<SubscriptionProvider>();
    final localUsed = clipProvider.localStorageUsedBytes;
    final cachedBytes = clipProvider.cachedRemoteStorageUsedBytes;
    final cachedCount = clipProvider.cachedRemoteClipCount;
    final deviceTotal = localUsed + cachedBytes + (_cacheBytes ?? 0);
    // 서버가 센 값이 있으면 그것을 쓴다. 앱이 기기 목록을 더한 값은
    // 기기마다 달라서 한도를 말할 근거가 못 된다(5차).
    final serverUsed =
        subscription.storageUsedBytes ?? clipProvider.serverStorageUsedBytes;
    final serverTotal = serverStorageQuotaBytes(subscription.tier);
    final serverProgress =
        serverTotal == 0 ? 0.0 : (serverUsed / serverTotal).clamp(0.0, 1.0);
    return Column(
      children: [
        storageUsageCard(
          context,
          icon: Icons.phone_android_rounded,
          title: '기기',
          // 450에서 숫자에 임시 파일을 더했는데 이 설명은 그대로였다.
          // 20 MB 가운데 17 MB가 임시 파일인데 '오프라인에서도 열 수 있는
          // 파일'이라고 해서, 묶음의 대부분에 대해 사실이 아니었다(5차 498).
          // 무엇을 더한 수인지 말하고, 줄일 길을 함께 알린다.
          // '이 앱이 이 기기에서 쓰는 용량'이라고 했는데, 문장·단어 DB·설정·
          // 웹 보기 같은 앱 데이터는 세지 않는다. 안드로이드 앱 정보는 사용자
          // 데이터 61 MB인데 여기는 9.3 MB였다(안드로이드 점검 127). 아래 칩
          // 셋을 더한 수라는 것만 말한다.
          // '임시 파일은 정리할 수 있어요.'가 뒤에 붙어 있었다. 이제 바로 아래
          // 단추가 그 일을 한다(군더더기 덜기, 12-28).
          subtitle:
              _leftSome ? cacheClearPartialMessage : '영상과 임시 파일이 쓰는 용량이에요.',
          // 전에는 보관한 영상만 세어서, 바로 옆 더보기 칸의 '임시 파일
          // 12.1 MB'와 숫자가 맞지 않았다(5차 450). 어느 쪽이 진짜 기기
          // 사용량인지 알 수 없었다. 이제 기기가 쓰는 것을 모두 더한다.
          usageText: formatBytes(deviceTotal),
          color: Theme.of(context).colorScheme.tertiary,
          breakdown: [
            storageLegendChip(
              context,
              label: '보관한 영상 ${formatBytes(localUsed)}',
              color: Theme.of(context).colorScheme.tertiary,
            ),
            storageLegendChip(
              context,
              label: '받아 둔 영상 ${formatBytes(cachedBytes)}',
              color: Theme.of(context).colorScheme.primary,
            ),
            storageLegendChip(
              context,
              label: _cacheBytes == null
                  ? '임시 파일 세는 중'
                  : '임시 파일 ${formatBytes(_cacheBytes!)}',
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
            ),
          ],
          // 더보기 데이터 칸에 따로 있던 두 칸이 하던 일. 받아 둔 영상이 없으면
          // 볼 것이 없어 그 단추는 두지 않는다.
          action: Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: const ValueKey('storage-clear-cache'),
                // 지울 것이 없으면(0 B) 꺼 둔다. 전에는 눌리고 '정리할 용량:
                // 0 B'라고 물었다. 아직 세는 중일 때도 꺼 둔다.
                onPressed:
                    _clearing || (_cacheBytes ?? 0) == 0 ? null : _clearCache,
                child: Text(_clearing ? '정리 중' : '임시 파일 정리'),
              ),
              if (cachedCount > 0)
                TextButton(
                  key: const ValueKey('storage-open-cached'),
                  onPressed: () => _openCachedVideos(context),
                  child: const Text('받아 둔 영상 보기'),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        storageUsageCard(
          context,
          icon: Icons.cloud_queue_rounded,
          title: '서버',
          subtitle:
              serverStorageSubtitle(subscription.tier, usedBytes: serverUsed),
          usageText: serverTotal == 0
              ? formatBytes(serverUsed)
              : '${formatBytes(serverUsed)} / ${formatBytes(serverTotal)}',
          // secondary(primarySoft)는 라이트의 흰 카드 위에서 아이콘이 거의
          // 안 보였다. 막대와 아이콘 모두 브랜드 파랑으로 맞춘다.
          color: Theme.of(context).colorScheme.primary,
          // 무료는 서버에 담을 곳이 0이라 채울 수 없는 막대였다(5차 449).
          // 0 / 0을 그린 빈 막대는 '아직 안 찼다'로 읽혀서 오히려 거짓말이다.
          progress: serverTotal == 0 ? null : serverProgress,
          // '구독하면 백업돼요'라고만 하고 갈 길이 없었다(5차 449).
          action: serverTotal == 0
              ? TextButton(
                  key: const ValueKey('storage-open-subscription'),
                  onPressed: () => _openSubscription(context),
                  child: const Text(subscriptionOpenButtonLabel),
                )
              : null,
        ),
        // Google Drive 저장은 더 쓰지 않는다(5차). 이미 연동한 사람에게만
        // 남은 파일과 '연동 해제'를 보여 주고, 연동하지 않은 사람에게는
        // 아예 보이지 않는다.
        if (context.watch<ClipProvider>().hasGoogleDriveLinked) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildDriveUsageCard(context),
        ],
      ],
    );
  }
}
