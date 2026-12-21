import 'package:material_ui/material_ui.dart';

import 'folder_access.dart';
import 'kind_badge.dart';
import 'photo.dart';
import 'photo_detail_page.dart';
import 'photo_loader.dart';

/// 一覧画面
class PhotoListPage extends StatefulWidget {
  const PhotoListPage({super.key});

  @override
  State<PhotoListPage> createState() => _PhotoListPageState();
}

class _PhotoListPageState extends State<PhotoListPage> {
  final _folderAccess = FolderAccess();
  late var _loader = PhotoLoader(_folderAccess);

  /// 一覧のスクロール位置。iPad では左上の戻るボタンのタップが
  /// 「ステータスバーのタップ（一番上に戻る）」としても届き、詳細画面から戻ると
  /// 一番上に戻ってしまう。Scaffold が一番上に戻す対象にしないよう、自分で持つ
  final _scrollController = ScrollController();

  FolderEntry? _folder;
  List<Photo> _photos = [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// カードを選び、見つかったフォルダの分から一覧に足していく
  Future<void> _pickFolder() async {
    final folder = await _folderAccess.pickFolder();
    if (folder == null) return;
    setState(() {
      _folder = folder;
      _loader = PhotoLoader(_folderAccess); // 前のカードのキャッシュは捨てる
      _photos = [];
      _loading = true;
      _error = null;
    });
    final files = <DcimFile>[];
    try {
      await for (final found in _folderAccess.listDcimFiles(folder)) {
        files.addAll(found);
        setState(() => _photos = groupPhotos(files));
      }
    } on Exception catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // 選んだフォルダの名前は出さない。カードのいちばん上を選ぶと、
        // iPadOS がカードに付けた識別子（意味のない英数字）になるため
        title: Text(
          _folder == null || _error != null
              ? 'DCIM Viewer'
              : 'DCIM Viewer（${_photos.length} 枚）',
        ),
        // 一覧を出したあとも読み込んでいる間は、上にバーを出す
        bottom: _loading && _photos.isNotEmpty
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _pickFolder,
        icon: const Icon(Icons.sd_card),
        label: const Text('カードを選ぶ'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_error case final error?) {
      return _Message(icon: Icons.error_outline, text: error);
    }
    if (_folder == null) {
      return const _Message(
        icon: Icons.photo_camera,
        text:
            'カメラの USB 接続モードを「マスストレージ」にして USB-C でつなぎ、\n'
            '「カードを選ぶ」から、左の「場所」に出るカードを選びます。\n'
            'DCIM と PRIVATE のフォルダが見えたら、そのまま右上の「開く」を押します',
      );
    }
    if (_photos.isEmpty) {
      return _loading
          ? const Center(child: CircularProgressIndicator())
          : const _Message(icon: Icons.photo_library, text: '写真がありません');
    }
    // builder なので、画面に出るセルの分だけ作られる（＝その分だけ読み込む）
    return GridView.builder(
      controller: _scrollController,
      // 下は「カードを選ぶ」ボタンに最後の行が隠れないように空ける
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.95,
      ),
      itemCount: _photos.length,
      itemBuilder: (context, index) => GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) =>
                PhotoDetailPage(loader: _loader, photo: _photos[index]),
          ),
        ),
        child: _PhotoTile(loader: _loader, photo: _photos[index]),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.loader, required this.photo});

  final PhotoLoader loader;
  final Photo photo;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        AspectRatio(
          aspectRatio: 3 / 2,
          child: ClipRRect(
            borderRadius: .circular(8),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: .expand,
                children: [
                  Image(
                    image: thumbnailImage(loader, photo),
                    fit: .contain,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                  Positioned(left: 6, top: 6, child: KindBadge(photo.kind)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(photo.name, style: textTheme.titleSmall, maxLines: 1),
        FutureBuilder(
          future: loader.exif(photo),
          builder: (context, snapshot) => Text(
            snapshot.data?.summary ?? '',
            style: textTheme.bodySmall,
            maxLines: 1,
            overflow: .ellipsis,
          ),
        ),
      ],
    );
  }
}

/// 画面の真ん中に出す案内
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: .min,
        children: [
          Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 16),
          Text(text, textAlign: .center),
        ],
      ),
    );
  }
}
