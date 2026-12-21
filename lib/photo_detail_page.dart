import 'package:material_ui/material_ui.dart';

import 'exif_info.dart';
import 'folder_access.dart';
import 'kind_badge.dart';
import 'photo.dart';
import 'photo_loader.dart';

/// 詳細画面。写真を大きく表示し、EXIF を並べる
class PhotoDetailPage extends StatefulWidget {
  const PhotoDetailPage({super.key, required this.loader, required this.photo});

  final PhotoLoader loader;
  final Photo photo;

  @override
  State<PhotoDetailPage> createState() => _PhotoDetailPageState();
}

class _PhotoDetailPageState extends State<PhotoDetailPage> {
  ImageProvider? _image;

  @override
  void dispose() {
    // 大きい画像は ImageCache から消しておく。
    // 残すと、一覧のサムネイルが追い出されて読み直しになる
    _image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final landscape = MediaQuery.orientationOf(context) == .landscape;
    final info = _InfoPanel(loader: widget.loader, photo: photo);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: .min,
          spacing: 8,
          children: [Text(photo.name), KindBadge(photo.kind)],
        ),
      ),
      // 横向きなら画像の右、縦向きなら下に EXIF
      body: landscape
          ? Row(
              children: [
                Expanded(child: _buildImage(context)),
                SizedBox(width: 360, child: info),
              ],
            )
          : Column(
              children: [
                Expanded(child: _buildImage(context)),
                SizedBox(height: 360, child: info),
              ],
            ),
    );
  }

  Widget _buildImage(BuildContext context) {
    // 画面の長い辺（物理ピクセル）まで縮めてデコードする
    final screen =
        MediaQuery.sizeOf(context) * MediaQuery.devicePixelRatioOf(context);
    final image = _image = fullImage(
      widget.loader,
      widget.photo,
      screen.longestSide.round(),
    );
    return ColoredBox(
      color: Colors.black,
      child: Image(
        image: image,
        fit: .contain,
        // 読み込むまでは、キャッシュにある一覧のサムネイルを出しておく
        frameBuilder: (context, child, frame, _) => frame != null
            ? child
            : Image(
                image: thumbnailImage(widget.loader, widget.photo),
                fit: .contain,
              ),
        errorBuilder: (_, _, _) =>
            const Center(child: Icon(Icons.broken_image_outlined, size: 48)),
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.loader, required this.photo});

  final PhotoLoader loader;
  final Photo photo;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ExifInfo>(
      future: loader.exif(photo),
      builder: (context, snapshot) {
        final exif = snapshot.data ?? const ExifInfo();
        return ListView(
          padding: const .symmetric(vertical: 8),
          children: [
            _InfoRow('撮影日時', exif.takenAt),
            _InfoRow('シャッタースピード', exif.shutterSpeed),
            _InfoRow('F値', exif.fNumber),
            _InfoRow('ISO 感度', exif.iso),
            _InfoRow('焦点距離', exif.focalLength),
            _InfoRow('レンズ', exif.lens),
            _InfoRow('カメラ', exif.camera),
            const Divider(),
            for (final file in [photo.jpeg, photo.raw].nonNulls)
              _InfoRow(file.name, _formatSize(file)),
          ],
        );
      },
    );
  }

  /// 例：9.8 MB
  static String _formatSize(DcimFile file) =>
      '${(file.entry.size / 1024 / 1024).toStringAsFixed(1)} MB';
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const .symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 16,
        children: [
          Text(label, style: textTheme.bodyMedium),
          Expanded(
            child: Text(
              value ?? '—',
              style: textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: .end,
            ),
          ),
        ],
      ),
    );
  }
}
