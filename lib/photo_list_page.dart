import 'package:material_ui/material_ui.dart';

import 'folder_access.dart';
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
  FolderEntry? _folder;
  List<DcimFile> _files = [];
  bool _loading = false;
  String? _error;

  Future<void> _pickFolder() async {
    final folder = await _folderAccess.pickFolder();
    if (folder == null) return;
    setState(() {
      _folder = folder;
      _loader = PhotoLoader(_folderAccess); // 前のフォルダのキャッシュは捨てる
      _files = [];
      _loading = true;
      _error = null;
    });
    try {
      final files = await _folderAccess.listDcimFiles(folder);
      // 撮影日時の新しい順。EXIF を読むには全ファイルを開く必要があるので、
      // カメラが撮影時に書き込む更新日時で並べる
      files.sort(
        (a, b) => b.entry.modifiedAtMillis.compareTo(a.entry.modifiedAtMillis),
      );
      setState(() => _files = files);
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
        title: Text(switch (_folder) {
          null => 'DCIM Viewer',
          final folder when _loading || _error != null => folder.name,
          final folder => '${folder.name}（${_files.length} ファイル）',
        }),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _pickFolder,
        icon: const Icon(Icons.sd_card),
        label: const Text('フォルダを選ぶ'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error case final error?) {
      return _Message(icon: Icons.error_outline, text: error);
    }
    if (_folder == null) {
      return const _Message(
        icon: Icons.photo_camera,
        text:
            'カメラを USB-C でつなぎ、「フォルダを選ぶ」から\n'
            'カードの DCIM フォルダ（またはカードそのもの）を選んでください',
      );
    }
    if (_files.isEmpty) {
      return const _Message(icon: Icons.photo_library, text: '写真がありません');
    }
    // builder なので、画面に出るセルの分だけ作られる（＝その分だけ読み込む）
    return GridView.builder(
      // 下は「フォルダを選ぶ」ボタンに最後の行が隠れないように空ける
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.95,
      ),
      itemCount: _files.length,
      itemBuilder: (context, index) =>
          _PhotoTile(loader: _loader, file: _files[index]),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.loader, required this.file});

  final PhotoLoader loader;
  final DcimFile file;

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
              child: file.extension == 'ARW'
                  ? const Icon(Icons.raw_on, size: 48)
                  : Image(
                      // 表示サイズ（論理 240px × 画面の倍率）まで縮めてデコードする
                      image: ResizeImage(
                        PhotoImage(loader, file),
                        width: 480,
                        height: 480,
                        policy: .fit,
                      ),
                      fit: .contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(file.name, style: textTheme.titleSmall, maxLines: 1),
        FutureBuilder(
          future: loader.exif(file),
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
