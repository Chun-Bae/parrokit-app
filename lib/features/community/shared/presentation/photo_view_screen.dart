import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';

/// 글에 붙은 사진을 화면 가득 연다. [index]번째부터 보인다.
Future<void> openPhotos(
  BuildContext context,
  List<ImageProvider> photos, {
  int index = 0,
}) =>
    pushAppScreen<void>(
      context,
      PhotoViewScreen(photos: photos, index: index),
      fullscreenDialog: true,
    );

/// 사진을 한 장씩 크게 본다. 옆으로 밀면 다음 사진, 두 손가락이나 두 번 누르기로
/// 확대한다.
///
/// 글 안에서는 사진이 정사각형으로 잘려, 세로로 긴 화면 사진은 가운데만 보이고
/// 전체를 볼 길이 없었다(손님 눈 목록 43 '커3'). 폭에 맞춰 그리고 긴 사진은 위에서
/// 아래로 내려 가며 본다.
class PhotoViewScreen extends StatefulWidget {
  const PhotoViewScreen({super.key, required this.photos, this.index = 0});

  final List<ImageProvider> photos;
  final int index;

  @override
  State<PhotoViewScreen> createState() => _PhotoViewScreenState();
}

class _PhotoViewScreenState extends State<PhotoViewScreen> {
  late final PageController _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;

  /// 확대한 동안에는 옆으로 밀기가 사진을 옮긴다. 다음 사진으로 넘어가지 않는다.
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final many = widget.photos.length > 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          appSystemBarsStyle(Brightness.dark, navigationBarColor: Colors.black),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
              itemCount: widget.photos.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => _ZoomablePhoto(
                photo: widget.photos[index],
                label: many ? '사진 ${index + 1}' : '사진',
                onZoomed: (zoomed) {
                  if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '닫기',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const Spacer(),
                    if (many)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: const ShapeDecoration(
                          color: Colors.black54,
                          shape: StadiumBorder(),
                        ),
                        child: Text(
                          '${_index + 1} / ${widget.photos.length}',
                          style: context.texts.bodyMedium
                              .copyWith(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.photo,
    required this.label,
    required this.onZoomed,
  });

  final ImageProvider photo;
  final String label;
  final ValueChanged<bool> onZoomed;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final _view = TransformationController();
  Offset _tapped = Offset.zero;

  @override
  void initState() {
    super.initState();
    _view.addListener(
        () => widget.onZoomed(_view.value.getMaxScaleOnAxis() > 1.01));
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final scale = _view.value.getMaxScaleOnAxis();
    // 누른 자리가 그대로 손가락 아래에 있게 키우고 줄인다.
    final by = scale > 1.01 ? 1 / scale : 2.5;
    final spot = _view.toScene(_tapped);
    final next = _view.value.clone()
      ..translateByDouble(spot.dx, spot.dy, 0, 1)
      ..scaleByDouble(by, by, 1, 1)
      ..translateByDouble(-spot.dx, -spot.dy, 0, 1);
    // 줄이면 옆이 비지 않게 왼쪽 끝을 맞춘다.
    if (by < 1) next.setEntry(0, 3, 0);
    _view.value = next;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          onDoubleTapDown: (details) => _tapped = details.localPosition,
          onDoubleTap: _toggleZoom,
          child: InteractiveViewer(
            transformationController: _view,
            constrained: false,
            minScale: 1,
            maxScale: 6,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: box.maxWidth,
                maxWidth: box.maxWidth,
                minHeight: box.maxHeight,
              ),
              child: Center(
                child: Image(
                  // 줄이지 않고 올라온 옛 사진도 폰이 버틸 크기로 펼친다.
                  image: ResizeImage(widget.photo, width: 2048),
                  width: box.maxWidth,
                  fit: BoxFit.fitWidth,
                  semanticLabel: widget.label,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const CircularProgressIndicator(color: Colors.white),
                  errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.broken_image,
                      color: Colors.white54,
                      size: 48),
                ),
              ),
            ),
          ),
        ),
      );
}
