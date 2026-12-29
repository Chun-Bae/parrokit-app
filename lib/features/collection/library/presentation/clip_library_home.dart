// 보관함 클립 탭의 새 화면 (개편 1단계, .claude/clip-redesign.md).
//
// 전에는 저장 위치(로컬/서버/클라우드) → 보기 방식 → 그룹 → 컬렉션 → 클립을
// 차례로 골라야 영상에 닿았다. 여기서는 위치를 고르지 않는다. 모든 위치의
// 클립을 한 목록으로 보여주고, 위치와 태그는 필터 칩으로 거른다. 컬렉션은
// "폴더"로 보여주고, 위치가 달라도 이름이 같으면 한 폴더로 합친다.
//
// 폴더 안에 폴더를 둘 수 있다. 이름에 '/'를 넣은 경로로 나타낸다(folder_tree.dart).
//
// 데이터는 바꾸지 않는다. 예전 화면은 그대로 있고, 더보기 > 앱 >
// "새 클립 화면"을 끄면 돌아간다(AppConfig.newClipLibrary).

import 'package:parrokit/features/collection/library/presentation/widgets/clip_storage_chip.dart';
import 'package:parrokit/core/shared/widgets/sound_cover.dart';
import 'package:parrokit/core/shared/widgets/swipe_pop_scope.dart';
import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/content/filtered_count_label.dart';
import 'package:parrokit/core/content/recent_clips_label.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'widgets/storage_state_label.dart';
import 'widgets/drive_migration_notice.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart' show Collection;
import 'package:parrokit/data/models/clip_item.dart';
import 'folder_picker_sheet.dart';
import 'folder_tree.dart';
import 'widgets/clip_delete_dialog.dart';
import 'widgets/clip_list_view.dart';
import 'widgets/lazy_clip_thumbnail.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/pick_delete_sheet.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 폴더 카드 한 칸의 가장 넓은 너비.
const double clipFolderTileMaxWidth = 260;

/// 폴더 카드 칸을 나누는 법. 폰에서는 두 칸, 넓은 화면에서는 칸이 늘어난다.
///
/// 전에는 언제나 두 칸에 높이를 너비에 맞췄다. 태블릿(가로 800)에서 카드
/// 하나가 380×146이 되고 폰을 눕히면 더 커져, 폴더 셋이 화면 절반을 차지했다
/// (손님 눈 목록 7 '초', 12-24 에뮬레이터). 높이는 글 두 줄에 맞춰 두고 글씨를
/// 키운 만큼만 늘린다.
SliverGridDelegate clipFolderGrid({double textScale = 1}) =>
    SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: clipFolderTileMaxWidth,
      mainAxisExtent: textScale <= 1 ? 72 : 72 + 36 * (textScale - 1),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
    );

/// 클립 탭이 지금 열어 둔 폴더의 경로. 맨 위면 null.
///
/// 보관함 오른쪽 위 '+'의 '클립 추가'가 읽는다. 폴더 안에서 그 단추로 클립을
/// 만들면 폴더가 안 골라져 있었다 - 폴더 머리의 추가 단추는 골라 주는데, 빈
/// 폴더 안내는 '오른쪽 위 + 단추'를 가리켰다(손님 눈 목록 5 '터', 12-24).
final ValueNotifier<String?> openClipFolderPath = ValueNotifier<String?>(null);

class ClipLibraryHome extends StatefulWidget {
  const ClipLibraryHome({super.key, this.active = true});

  /// 보관함에서 클립 탭이 지금 보이는지. 안 보이는 탭에서 뒤로가 폴더를 닫지 않게 한다.
  final bool active;

  @override
  State<ClipLibraryHome> createState() => _ClipLibraryHomeState();
}

class _ClipLibraryHomeState extends State<ClipLibraryHome>
    with AutomaticKeepAliveClientMixin {
  /// 보관함 탭을 옆으로 넘겼다 돌아올 때마다 새로 만들어지며 로딩 표시가
  /// 깜빡였다. 화면을 살려 둔다.
  @override
  bool get wantKeepAlive => true;

  static const _all = '전체';

  List<ClipItem> _clips = [];

  /// 맨 위 폴더들.
  List<ClipFolder> _folders = [];
  Map<String, ClipFolder> _byPath = {};
  bool _loading = true;
  bool _loadingNow = false;

  /// 마지막 읽기가 실패했는지. 전에는 실패해도 말없이 빈 보관함을 보였다
  /// (반복 377에서 찾음, 2026-12-03 고침).
  bool _loadFailed = false;
  bool _reloadAgain = false;

  /// 이 목록을 읽을 때 서버 클립을 다 받았는지. 목록과 같이 바뀌어야 다 받은
  /// 순간에 '아직 클립이 없어요'가 번쩍이지 않는다.
  ServerClipsPull _serverPull = ServerClipsPull.done;

  /// 위치 필터: '전체' 또는 storageMode. 태그 필터는 이름.
  String _location = _all;
  String? _tag;
  final _chipScroll = ScrollController();
  ClipFolder? _openFolder;

  Timer? _debounce;
  ClipProvider? _clipProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _clipProvider = context.read<ClipProvider>()
        ..addListener(_onClipsMaybeChanged);
      _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    openClipFolderPath.value = null;
    _clipProvider?.removeListener(_onClipsMaybeChanged);
    _chipScroll.dispose();
    super.dispose();
  }

  /// 옮기기·삭제·편집 뒤 ClipProvider가 알린다. 몰려 오므로 한 번으로 모은다.
  void _onClipsMaybeChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  /// 불러올 위치. Drive 연동 여부는 앱이 켜진 뒤 늦게 정해지기도 해서 보지
  /// 않는다. 연동이 안 됐으면 Drive 클립은 가시성 필터에서 빠진다.
  ///
  /// 서버 자리도 구독을 보지 않고 늘 읽는다. 전에는 구독이 끝나면 백업해 둔
  /// 클립이 목록에서 말없이 빠져 '아직 클립이 없어요'가 떴다. 서버에는 그대로
  /// 있고 쇼츠·검색에는 나오는데 보관함만 비었다(손님 눈 목록 30 '쿠2', 12-26).
  /// 구독이 정하는 것은 **새로 백업하기**뿐이고 그것은 서버가 막는다.
  static const _fetchModes = ClipStorageConstants.allStorageModes;

  /// 칩으로 보여줄 위치. 클립이 있거나 Drive가 연동된 위치만.
  bool _importingDrive = false;

  /// 아직 Drive에 남아 있는 클립 수.
  int get _driveClipCount => _clips
      .where((c) =>
          c.clip.storageMode == ClipStorageConstants.storageModeGoogleDrive)
      .length;

  /// Drive에 남은 클립을 모두 기기로 가져온다. 가져오면 Drive 파일은
  /// 지워지므로 먼저 묻는다.
  /// 더보기의 '백업'과 같은 창을 띄운다. 보관함에서 바로 만들 수 있게(5차).
  /// 클립 카드에서 부르는 백업. 여기서는 클립만 켜 둔 채로 고르게 한다
  /// (5차 349). 345에서 백업이 문장·단어까지 담게 되면서, 이 단추는 묻지도
  /// 않고 다 담고 있었다.
  Future<void> _importDriveClips(BuildContext context) async {
    final targets = _clips
        .where((c) =>
            c.clip.storageMode == ClipStorageConstants.storageModeGoogleDrive)
        .map((c) => c.clip.id)
        .toList();
    if (targets.isEmpty) return;

    // 묻기 전에 Provider를 잡아 둔다. 창을 기다린 뒤 context를 다시 쓰면
    // 그 사이 화면이 사라졌을 수 있다.
    final provider = _clipProvider ?? context.read<ClipProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(driveNoticeConfirmTitle),
        content: Text(driveNoticeConfirmBody(targets.length)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
            key: const ValueKey('confirm-drive-import'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(driveNoticeActionLabel),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _importingDrive = true);
    var failed = 0;
    for (final id in targets) {
      final ok = await provider.moveClipToLocal(id);
      if (!ok) failed++;
    }
    if (!mounted) return;
    setState(() => _importingDrive = false);
    showToast(failed == 0 ? driveNoticeDoneToast : driveNoticeFailToast);
    await _load();
  }

  List<String> _chipModes(ClipProvider provider) => [
        // Drive는 연동 여부가 아니라 '남은 클립이 있는지'로만 보여 준다(5차).
        for (final mode in _fetchModes)
          if (mode == ClipStorageConstants.storageModeLocal ||
              _clips.any((c) => c.clip.storageMode == mode))
            mode,
      ];

  Future<void> _load() async {
    if (_loadingNow) {
      _reloadAgain = true;
      return;
    }
    final provider = _clipProvider ?? context.read<ClipProvider>();
    _loadingNow = true;
    final serverPull = provider.serverClipsPull;
    try {
      const modes = _fetchModes;
      final clipLists =
          await Future.wait(modes.map(provider.fetchClipItemsByStorageMode));
      final collectionLists =
          await Future.wait(modes.map(provider.fetchVisibleCollectionsFor));
      final clips = [for (final list in clipLists) ...list]
        ..sort((a, b) => b.clip.id.compareTo(a.clip.id));

      final counts = <int, int>{};
      for (final item in clips) {
        final id = item.clip.collectionId;
        if (id != null) counts[id] = (counts[id] ?? 0) + 1;
      }
      final (folders, byPath) = buildFolderTree(
        [
          for (final c in collectionLists.expand((c) => c)) (c.id, c.name),
        ],
        counts,
        // '새 폴더'로 만든 빈 폴더도 보인다(5차).
        keepEmpty: true,
      );

      if (!mounted) return;
      setState(() {
        _serverPull = serverPull;
        _clips = clips;
        _folders = folders;
        _byPath = byPath;
        _loading = false;
        _loadFailed = false;
        if (_openFolder != null) {
          // 클립을 옮기거나 지워 폴더가 사라졌으면 남아 있는 가장 가까운 위로 간다.
          ClipFolder? next;
          for (var path = _openFolder!.path;
              path.isNotEmpty && next == null;
              path = path.contains('/')
                  ? path.substring(0, path.lastIndexOf('/'))
                  : '') {
            next = byPath[path];
          }
          _openFolder = next;
          openClipFolderPath.value = next?.path;
        }
        // 고른 태그나 위치의 마지막 클립이 사라졌으면 전체로 돌아간다. 고른 칩은
        // 없어졌는데 목록만 비어 있었다(손님 눈 목록 39 '라3').
        if (!_chipModes(provider).contains(_location)) _location = _all;
        if (_tag != null && !hasTag(_tagsHere, _tag!)) {
          _tag = null;
          if (_chipScroll.hasClients) _chipScroll.jumpTo(0);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    } finally {
      _loadingNow = false;
      if (_reloadAgain) {
        _reloadAgain = false;
        unawaited(_load());
      }
    }
  }

  Future<void> _refresh() async {
    final provider = context.read<ClipProvider>();
    await Future.wait([
      provider.pullRemoteServerClips(),
      if (provider.hasGoogleDriveLinked) provider.pullRemoteCloudClips(),
    ].map((f) => f.catchError((_) => 0)));
    await _load();
  }

  /// 태그나 위치로 거르고 있는지. 거르면 개수를 '보이는 것 / 전체'로 적는다.
  /// 전에는 태그만 봐서, 위치로 걸러 목록이 줄어도 전체 수만 적었다(반복 377).
  bool get _isFiltered => _tag != null || _location != _all;

  List<ClipItem> get _filtered => _clips.where((item) {
        if (_openFolder != null &&
            !_openFolder!.collectionIds.contains(item.clip.collectionId)) {
          return false;
        }
        if (_location != _all && item.clip.storageMode != _location) {
          return false;
        }
        if (_tag != null && !item.tags.any((t) => sameTag(t.name, _tag!))) {
          return false;
        }
        return true;
      }).toList();

  /// 지금 보는 곳(전체나 열린 폴더)의 클립에 붙은 태그. [sameTag]는 하나로 본다.
  List<String> get _tagsHere {
    final byKey = <String, String>{};
    for (final item in _clips) {
      if (_openFolder != null &&
          !_openFolder!.collectionIds.contains(item.clip.collectionId)) {
        continue;
      }
      for (final tag in item.tags) {
        byKey.putIfAbsent(tagKey(tag.name), () => tag.name);
      }
    }
    return [for (final key in byKey.keys.toList()..sort()) byKey[key]!];
  }

  Future<void> _openClip(int clipId) async {
    final serverOnly =
        _clips.any((item) => item.clip.id == clipId && !item.onDevice);
    await context.push(AppRoutes.clipsPlayPathOf(clipId));
    // 열면 이 기기로 받아진다. 돌아왔을 때 '서버에만'이 남아 있지 않게.
    if (serverOnly && mounted) await _load();
  }

  void _enterFolder(ClipFolder? folder) => setState(() {
        _openFolder = folder;
        openClipFolderPath.value = folder?.path;
        _tag = null;
      });

  /// 클립 만들기 화면을 [path] 폴더로 열어 둔다. 폴더는 첫 클립을 저장할 때 생긴다
  /// (빈 컬렉션은 앱이 정리하므로 빈 폴더를 따로 저장하지 않는다).
  void _createClipIn(String path) => context.push(
        '${AppRoutes.clipsPath}/${AppRoutes.clipsCreatePath}'
        '?collectionName=${Uri.encodeComponent(path)}',
      );

  /// 폴더를 고르지 않은 채 클립 만들기를 연다. 보관함 오른쪽 위 '+'의 '클립
  /// 추가'와 같은 곳이다.
  void _createClip() =>
      context.push('${AppRoutes.clipsPath}/${AppRoutes.clipsCreatePath}');

  /// 열린 폴더의 이름 바꾸기·지우기.
  Future<void> _manageFolder(ClipFolder folder) async {
    final inside = folder.folderCount;
    final action = await showAppSheet<String>(
      context: context,
      scrolls: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_filtered.isNotEmpty) ...[
            ListTile(
              key: const ValueKey('folder-move-clips'),
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('클립을 다른 폴더로 옮기기'),
              onTap: () => Navigator.pop(sheetContext, 'move'),
            ),
            ListTile(
              key: const ValueKey('folder-delete-clips'),
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('클립 여러 개 지우기'),
              onTap: () => Navigator.pop(sheetContext, 'delete-clips'),
            ),
          ],
          ListTile(
            key: const ValueKey('folder-rename'),
            leading: const Icon(Icons.drive_file_rename_outline_rounded),
            title: const Text('이름 바꾸기'),
            onTap: () => Navigator.pop(sheetContext, 'rename'),
          ),
          ListTile(
            key: const ValueKey('folder-delete'),
            // 클립이 있어 못 지울 때는 빨간색 대신 흐리게 둔다.
            leading: Icon(Icons.delete_outline_rounded,
                color: folder.totalCount == 0
                    ? Theme.of(sheetContext).colorScheme.error
                    : null),
            title: Text('폴더 지우기',
                style: folder.totalCount == 0
                    ? TextStyle(color: Theme.of(sheetContext).colorScheme.error)
                    : null),
            subtitle: folder.totalCount > 0
                ? Text('클립 ${folder.totalCount}개를 먼저 옮기거나 지워야 해요')
                : inside > 0
                    ? Text('안의 빈 폴더 $inside개도 함께 지워져요')
                    : null,
            enabled: folder.totalCount == 0,
            onTap: () => Navigator.pop(sheetContext, 'delete'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'move') return _pickAndMove();
    if (action == 'delete-clips') return _pickAndDelete();
    final provider = _clipProvider ?? context.read<ClipProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (action == 'rename') {
      final name = await showRenameFolderDialog(context,
          currentName: folder.name,
          taken: (folder.parent?.children ?? _folders).map((f) => f.name));
      if (!mounted || name == null) return;
      final parent = folder.parent;
      final newPath =
          normalizeFolderPath(parent == null ? name : '${parent.path}/$name');
      if (_byPath.containsKey(newPath)) {
        messenger.showSnackBar(SnackBar(content: Text("'$name' 폴더가 이미 있어요.")));
        return;
      }
      try {
        await provider.renameFolderPath(folder.path, newPath);
      } catch (_) {
        messenger.showSnackBar(
            const SnackBar(content: Text('이름을 바꾸지 못했어요. 다시 시도해 주세요.')));
        return;
      }
      await _load();
      if (!mounted) return;
      // 바뀐 이름은 폴더 머리에 바로 보인다. 따로 말하지 않는다.
      setState(() {
        _openFolder = _byPath[newPath];
        openClipFolderPath.value = _openFolder?.path;
      });
    } else if (action == 'delete') {
      // 빈 폴더라 잃을 것이 이름뿐이다. 묻는 대신 지우고 되돌릴 수 있게 한다.
      final List<Collection>? deleted;
      try {
        deleted = await provider.deleteEmptyFolderPath(folder.path);
      } catch (_) {
        showToast('폴더를 지우지 못했어요. 다시 시도해 주세요.');
        return;
      }
      if (!mounted) return;
      if (deleted == null) {
        showToast('폴더에 클립이 있어 지우지 않았어요.');
        return;
      }
      setState(() {
        _openFolder = folder.parent;
        openClipFolderPath.value = _openFolder?.path;
      });
      await _load();
      final gone = deleted;
      showUndoToast(messenger, "'${folder.name}' 폴더를 지웠어요.",
          onUndo: () => provider.restoreFolders(gone));
    }
  }

  /// 이 클립을 지우면 비어서 사라지는 폴더의 이름.
  String? _folderGoneWith(ClipItem item) =>
      _foldersGoneWith([item]).firstOrNull;

  /// [items]를 지우면 비어서 사라지는 폴더들의 이름. 마지막 클립을 지우면 폴더도
  /// 함께 치우므로(collection_pruning.dart) 지우기 전에 알린다.
  List<String> _foldersGoneWith(List<ClipItem> items) => [
        for (final folder in _byPath.values)
          if (folder.children.isEmpty &&
              folder.totalCount > 0 &&
              folder.totalCount ==
                  items
                      .where((item) =>
                          folder.collectionIds.contains(item.clip.collectionId))
                      .length)
            folder.name,
      ];

  ClipFolder? _folderOf(ClipItem item) => _byPath.values
      .where((f) => f.collectionIds.contains(item.clip.collectionId))
      .firstOrNull;

  /// 고르는 창의 줄. 지금 보이는 것만 준다(문장·단어 탭과 같다).
  List<PickDeleteItem> _pickRows(List<ClipItem> items) => [
        for (final item in items)
          PickDeleteItem(
            id: '${item.clip.id}',
            title: item.clip.title,
            detail: [
              clipClock(item.clip.durationMs),
              if (_openFolder == null)
                if (_folderOf(item) case final folder?) folder.name,
            ].join(' · '),
            picture: LazyClipThumbnail(clip: item.clip, duration: null),
          ),
      ];

  /// 여러 클립을 골라 한 번에 지운다. 전에는 하나에 세 번씩(메뉴, 지우기, 확인)
  /// 눌러야 했다(12-29).
  Future<void> _pickAndDelete() async {
    final items = _filtered;
    List<ClipItem> of(Set<String> ids) => [
          for (final item in items)
            if (ids.contains('${item.clip.id}')) item
        ];
    final ids = await showPickSheet(
      context,
      noun: '클립',
      title: '지울 클립',
      go: (count) => '$count개 지우기',
      danger: true,
      items: _pickRows(items),
      confirm: (sheet, ids) => confirmDeleteClips(sheet, of(ids),
          foldersGone: _foldersGoneWith(of(ids))),
    );
    if (!mounted || ids == null) return;
    // 얼마나 지웠는지는 덮개가 적는다.
    await (_clipProvider ?? context.read<ClipProvider>())
        .deleteClipsById([for (final item in of(ids)) item.clip.id]);
  }

  /// 여러 클립을 골라 한 폴더로 옮긴다. 전에는 클립마다 편집 화면에 들어가 폴더를
  /// 고르고 저장해야 했다(12-29).
  Future<void> _pickAndMove() async {
    final items = _filtered;
    final messenger = ScaffoldMessenger.of(context);
    final provider = _clipProvider ?? context.read<ClipProvider>();
    String? to;
    final ids = await showPickSheet(
      context,
      noun: '클립',
      title: '옮길 클립',
      go: (count) => '$count개 옮길 폴더 고르기',
      items: _pickRows(items),
      // 고르는 창 위에 띄운다. 폴더를 안 고르고 닫아도 골라 둔 클립은 그대로다.
      confirm: (sheet, _) async {
        to = await showFolderPicker(sheet,
            existingNames: _byPath.keys, selected: _openFolder?.path);
        return to != null;
      },
    );
    if (!mounted || ids == null || to == null) return;
    final path = normalizeFolderPath(to!);
    final name = path.split('/').last;
    final before = {
      for (final item in items)
        if (ids.contains('${item.clip.id}'))
          if (_folderOf(item)?.path case final from when from != path)
            item.clip.id: from,
    };
    if (before.isEmpty) {
      showToast("이미 '$name' 폴더에 있어요.");
      return;
    }
    try {
      await provider
          .moveClipsToFolders({for (final id in before.keys) id: path});
    } catch (_) {
      showToast('클립을 옮기지 못했어요. 다시 시도해 주세요.');
      return;
    }
    showUndoToast(messenger, "클립 ${before.length}개를 '$name' 폴더로 옮겼어요.",
        onUndo: () => provider.moveClipsToFolders(before));
  }

  /// 방금 만든 폴더의 칸.
  final _madeKey = GlobalKey();
  String? _madePath;

  /// 지금 폴더 안(맨 위면 맨 위)에 새 폴더를 만든다. 예전엔 이름을 받은 뒤
  /// 클립 만들기로 넘어가 첫 클립을 저장해야 폴더가 생겼다(5차, 사용자 요청으로
  /// 폴더만 만든다). 폴더는 기기(로컬)에 만들고, 다른 위치의 클립도 같은 이름이면
  /// 이 폴더에 함께 보인다.
  Future<void> _newFolder() async {
    final parent = _openFolder;
    final name = await showNewFolderDialog(context,
        parentName: parent?.name,
        createsNow: true,
        taken: (parent?.children ?? _folders).map((f) => f.name));
    if (!mounted || name == null) return;
    final path =
        normalizeFolderPath(parent == null ? name : '${parent.path}/$name');
    final messenger = ScaffoldMessenger.of(context);
    if (_byPath.containsKey(path)) {
      messenger.showSnackBar(SnackBar(content: Text("'$name' 폴더가 이미 있어요.")));
      return;
    }
    final provider = _clipProvider ?? context.read<ClipProvider>();
    try {
      await provider.libraryEntitySyncCoordinator
          .createCollection(path, ClipStorageConstants.storageModeLocal);
    } catch (e) {
      messenger.showSnackBar(
          const SnackBar(content: Text('폴더를 만들지 못했어요. 다시 시도해 주세요.')));
      return;
    }
    _madePath = path;
    await _load();
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    // 새 폴더가 눈앞에 뜨면 따로 말하지 않는다. 조금 가려졌으면 끌어올리고,
    // 폴더가 많아 멀리 있을 때만 말로 알린다.
    final tile = _madeKey.currentContext;
    if (tile != null && tile.mounted) {
      await Scrollable.ensureVisible(tile,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    } else {
      messenger.showSnackBar(SnackBar(content: Text("'$name' 폴더를 만들었어요.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final provider = context.watch<ClipProvider>();
    final recents = context.watch<ClipActivityProvider>().recent6;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    // 읽은 것이 하나도 없는데 실패했으면 빈 보관함이 아니라 까닭과 다시
    // 읽기를 보인다. 전에 읽어 둔 것이 있으면 그것을 그대로 둔다.
    if (_loadFailed && _clips.isEmpty && _folders.isEmpty) {
      return AppEmptyState(
        key: const ValueKey('library-home-load-failed'),
        icon: Icons.cloud_off_rounded,
        title: loadFailedMessage,
        description: '잠시 뒤 다시 해 주세요.',
        actionLabel: '다시 불러오기',
        onAction: () {
          setState(() => _loading = true);
          _load();
        },
      );
    }

    final items = _filtered;
    final tags = _tagsHere;
    // 다 같은 자리에 있으면 줄마다 '이 기기에만'이 되풀이됐다. 제목 옆에 한 번만
    // 적는다. 거르는 칩도 자리가 섞였을 때만 나온다(12-28).
    final storage = ClipStorageChip.sameFor(_clips) &&
            ClipStorageChip.labelOf(_clips.first) != null
        ? ClipStorageChip(_clips.first)
        : null;

    final slivers = <Widget>[
      if (_openFolder != null) ...[
        SliverToBoxAdapter(child: _folderHeader(context, _openFolder!)),
        ..._folderGrid(context, _openFolder!.children),
        // 빈 폴더에서는 '이 폴더의 클립 0개'와 '아직 클립이 없어요'가 같은 말이다.
        if (_openFolder!.totalCount > 0)
          SliverToBoxAdapter(
            child: _sectionTitle(context, '이 폴더의 클립',
                chip: storage,
                trailing: filteredCountLabel(
                    shown: items.length,
                    all: _openFolder!.directCount,
                    filtered: _isFiltered,
                    suffix: '개')),
          ),
      ] else ...[
        if (showsRecentClips(
            recents: recents.length, clips: _clips.length)) ...[
          SliverToBoxAdapter(child: _sectionTitle(context, recentClipsTitle)),
          SliverToBoxAdapter(child: _recentRow(context, recents)),
        ],
        ..._folderGrid(context, _folders),
        // 클립이 하나도 없으면 이 머리를 그리지 않는다. '모든 클립 0개' 바로 밑에
        // '아직 클립이 없어요'가 같은 말을 또 했다(12-28).
        if (_clips.isNotEmpty)
          SliverToBoxAdapter(
            // 태그로 거르면 아래 목록은 줄어드는데 이 숫자는 전체를 세고
            // 있었다(5차 483). 단어 탭에서 고친 것과 같은 결함이다.
            child: _sectionTitle(context, '모든 클립',
                chip: storage,
                trailing: filteredCountLabel(
                    shown: items.length,
                    all: _clips.length,
                    filtered: _isFiltered,
                    suffix: '개'),
                action: _clipsMenu(items)),
          ),
      ],
      SliverToBoxAdapter(
        child: DriveMigrationNotice(
          clipCount: _driveClipCount,
          busy: _importingDrive,
          onImport: () => _importDriveClips(context),
        ),
      ),
      SliverToBoxAdapter(child: _serverOnlyRow(context, provider)),
      SliverToBoxAdapter(
        child: _filterChips(context, provider, tags),
      ),
      if (_clips.isEmpty && _serverPull == ServerClipsPull.receiving)
        const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()))
      else if (_clips.isEmpty && _serverPull == ServerClipsPull.failed)
        SliverFillRemaining(
          hasScrollBody: false,
          child: AppEmptyState(
            icon: Icons.cloud_off_rounded,
            title: '백업한 클립을 아직 못 받았어요',
            // 전에는 "화면을 아래로 당겨 주세요"라고 손짓을 글로 시켰다. 쇼츠의
            // 같은 화면처럼 단추를 둔다(12-28). 당겨도 된다.
            description: '인터넷을 확인하고 다시 해 주세요.',
            actionLabel: '다시 받기',
            onAction: _refresh,
            compact: true,
          ),
        )
      else if (items.isEmpty && _isFiltered)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: AppEmptyState(
            title: '고른 조건에 맞는 클립이 없어요.',
            compact: true,
          ),
        )
      // 클립이 안의 폴더에만 있을 때. 바로 위 폴더 칸에 '3개'가 있는데 그 밑에
      // '아직 클립이 없어요'가 떴다(12-26 에뮬레이터).
      else if (items.isEmpty && (_openFolder?.totalCount ?? 0) > 0)
        const SliverToBoxAdapter(child: SizedBox.shrink())
      else
        ...ClipListView(
          items: items,
          showHeader: false,
          showStorage: storage == null,
          folderGoneWith: _folderGoneWith,
          onOpen: (ci) => _openClip(ci.clip.id),
          // 폴더 안에서는 그 폴더가 골라진 채로 연다.
          onAddClip: _openFolder == null
              ? _createClip
              : () => _createClipIn(_openFolder!.path),
        ).buildSlivers(context),
      SliverToBoxAdapter(
        child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
      ),
    ];

    // 안드로이드 뒤로: 폴더 안이면 한 단계 위로(폴더 머리의 화살표와 같다). 전엔 폴더 안에서도
    // 홈 탭으로 가 버렸다(점검 2번, 12-20). 맨 위면 셸이 받아 홈으로 간다.
    return SwipePopScope(
      canPop: !widget.active || _openFolder == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openFolder != null) _enterFolder(_openFolder!.parent);
      },
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: slivers,
        ),
      ),
    );
  }

  /// 이 기기로 아직 안 받은 클립이 있으면, 한꺼번에 받는 화면으로 가는 줄.
  /// 받는 중이면 몇 개째인지 보인다.
  Widget _serverOnlyRow(BuildContext context, ClipProvider provider) {
    final progress = provider.keepProgress;
    final count = _clips.where((item) => !item.onDevice).length;
    if (count == 0 && progress == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      key: const ValueKey('server-only-clips'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(Icons.cloud_download_outlined, color: cs.primary),
      title: Text(progress == null
          ? '서버에만 있는 클립 $count개'
          : '영상 받는 중 ${progress.done} / ${progress.total}'),
      trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
      onTap: () => context.pushNamed(AppRoutes.storageCacheManagement),
    );
  }

  Widget _sectionTitle(BuildContext context, String text,
      {Widget? chip, String? trailing, Widget? action}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, action == null ? 18 : 8, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(text,
                    style: context.texts.titleMedium.copyWith(
                        color: cs.onSurface, fontWeight: FontWeight.w700)),
                if (chip != null) chip,
              ],
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(trailing,
                  style: context.texts.labelMedium
                      .copyWith(color: cs.onSurfaceVariant)),
            ),
          if (action != null) action,
        ],
      ),
    );
  }

  /// 문장·단어 탭의 '문장 관리', '단어 관리'와 같은 모양. 폴더 안에서는 폴더 머리의
  /// 메뉴가 같은 일을 한다.
  Widget _clipsMenu(List<ClipItem> items) => PopupMenuButton<VoidCallback>(
        key: const ValueKey('clip-manage'),
        // 거른 것에 클립이 없으면 고를 것도 없다.
        enabled: items.isNotEmpty,
        tooltip: '클립 관리',
        icon: const Icon(Icons.more_horiz_rounded),
        onSelected: (open) => open(),
        itemBuilder: (_) => [
          PopupMenuItem(
              key: const ValueKey('clip-pick-move'),
              value: _pickAndMove,
              child: const ListTile(
                  leading: Icon(Icons.drive_file_move_outline),
                  title: Text('폴더로 옮기기'))),
          // 하나뿐이면 '여러 개'를 고를 일이 없다. 하나는 밀어서 지운다.
          if (items.length > 1)
            PopupMenuItem(
                key: const ValueKey('clip-pick-delete'),
                value: _pickAndDelete,
                child: const ListTile(
                    leading: Icon(Icons.delete_outline_rounded),
                    title: Text(pickDeleteLabel))),
        ],
      );

  /// '폴더' 제목 + 새 폴더 버튼 + 폴더 칸. 맨 위와 폴더 안에서 같이 쓴다.
  List<Widget> _folderGrid(BuildContext context, List<ClipFolder> folders) => [
        SliverToBoxAdapter(
          child: _sectionTitle(
            context,
            '폴더',
            action: TextButton.icon(
              key: const ValueKey('new-clip-folder'),
              onPressed: _newFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('새 폴더'),
            ),
          ),
        ),
        if (folders.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: clipFolderGrid(
                  textScale: MediaQuery.textScalerOf(context).scale(14) / 14),
              delegate: SliverChildListDelegate([
                for (final folder in folders) _folderTile(context, folder),
              ]),
            ),
          ),
      ];

  Widget _recentRow(
    BuildContext context,
    List<(int, Uint8List?, String?, String?)> recents,
  ) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 118,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: recents.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final (clipId, thumb, title, _) = recents[index];
          return InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => _openClip(clipId),
            child: Semantics(
                button: true,
                child: SizedBox(
                  width: 144,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: thumb != null
                              ? CoverBuilder(
                                  bytes: thumb,
                                  builder: (context, soundOnly) => soundOnly
                                      ? const SoundCover(iconSize: 32)
                                      : Image.memory(thumb,
                                          fit: BoxFit.cover,
                                          // 영상 크기 그대로 풀지 않는다
                                          // (EpisodeThumbnail과 같은 까닭).
                                          cacheWidth: (200 *
                                                  MediaQuery.devicePixelRatioOf(
                                                      context))
                                              .round()))
                              : Container(
                                  color: cs.surfaceContainerHighest,
                                  child: Icon(Icons.play_arrow_rounded,
                                      color: cs.onSurfaceVariant),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.labelMedium
                            .copyWith(color: cs.onSurface),
                      ),
                    ],
                  ),
                )),
          );
        },
      ),
    );
  }

  Widget _folderTile(BuildContext context, ClipFolder folder) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      key: folder.path == _madePath ? _madeKey : null,
      color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => _enterFolder(folder),
        child: Semantics(
            button: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                      folder.children.isEmpty
                          ? Icons.folder_rounded
                          : Icons.folder_copy_rounded,
                      size: 22,
                      color: context.tokens.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(folder.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.labelLarge.copyWith(
                                color: cs.onSurface,
                                fontWeight: FontWeight.w700)),
                        Text(
                            folder.children.isEmpty
                                ? '${folder.totalCount}개'
                                : '${folder.totalCount}개 · 폴더 ${folder.children.length}',
                            style: context.texts.labelSmall
                                .copyWith(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            )),
      ),
    );
  }

  Widget _folderHeader(BuildContext context, ClipFolder folder) {
    final cs = Theme.of(context).colorScheme;
    final trail = folder.trail;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 한 단계 위로. 맨 위 폴더면 모든 클립으로.
              IconButton(
                key: const ValueKey('folder-up'),
                tooltip: folder.parent == null
                    ? '모든 클립으로'
                    : euro(folder.parent!.name),
                onPressed: () => _enterFolder(folder.parent),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Icon(Icons.folder_open_rounded,
                  size: 22, color: context.tokens.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        context.texts.titleLarge.copyWith(color: cs.onSurface)),
              ),
              // 폴더가 비었으면 아래 빈 화면의 '클립 추가' 단추가 같은 일을 한다.
              if (folder.totalCount > 0)
                IconButton(
                  key: const ValueKey('folder-add-clip'),
                  tooltip: '이 폴더에 클립 추가',
                  onPressed: () => _createClipIn(folder.path),
                  icon: const Icon(Icons.video_call_outlined),
                ),
              // 새 보관함에는 폴더 이름 바꾸기·지우기가 없어 예전 화면으로
              // 돌아가야 했다(5차).
              IconButton(
                key: const ValueKey('folder-manage'),
                tooltip: '폴더 관리',
                onPressed: () => _manageFolder(folder),
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ],
          ),
          // 폴더 안의 폴더면 경로를 보여주고, 누르면 그 단계로 간다.
          if (trail.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 12),
              child: Row(children: [
                Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => _enterFolder(null),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 4),
                        child: Text('클립',
                            style: context.texts.labelMedium
                                .copyWith(color: cs.onSurfaceVariant)),
                      ),
                    )),
                for (final step in trail) ...[
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: cs.onSurfaceVariant),
                  Semantics(
                      button: step != folder,
                      child: InkWell(
                        onTap: step == folder ? null : () => _enterFolder(step),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          child: Text(step.name,
                              style: context.texts.labelMedium.copyWith(
                                  color: step == folder
                                      ? cs.onSurface
                                      : context.tokens.primary,
                                  fontWeight: step == folder
                                      ? FontWeight.w700
                                      : FontWeight.w500)),
                        ),
                      )),
                ],
              ]),
            ),
        ],
      ),
    );
  }

  Widget _filterChips(
    BuildContext context,
    ClipProvider provider,
    List<String> tags,
  ) {
    final modes = _chipModes(provider);
    // 고를 것이 '전체' 하나뿐이면 줄을 두지 않는다. 태그도 없고 저장 자리도 한
    // 가지인 사람에게는 눌러도 달라질 것이 없는 칩이었다(군더더기 덜기, 12-28).
    if (modes.length <= 1 && tags.isEmpty) return const SizedBox.shrink();
    // 거르개도 목록 칩과 같은 말을 쓴다(5차).
    String label(String mode) => storageStateLabel(mode) ?? mode;
    Widget chip(String text, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            // 긴 태그 하나가 줄을 다 차지해 뒤에 더 있는지 몰랐다.
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => onTap(),
          ),
        );
    return SizedBox(
      height: 48,
      child: ListView(
        controller: _chipScroll,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        scrollDirection: Axis.horizontal,
        children: [
          chip(_all, _location == _all && _tag == null, () {
            setState(() {
              _location = _all;
              _tag = null;
            });
          }),
          if (modes.length > 1)
            for (final mode in modes)
              chip(
                  label(mode),
                  _location == mode,
                  () => setState(
                      () => _location = _location == mode ? _all : mode)),
          for (final tag in tags)
            chip(
                tagLabel(tag),
                _tag != null && sameTag(_tag!, tag),
                () => setState(() =>
                    _tag = _tag != null && sameTag(_tag!, tag) ? null : tag)),
        ],
      ),
    );
  }
}
