import 'package:material_ui/material_ui.dart';

import 'folder_access.dart';

/// 一覧画面
class PhotoListPage extends StatefulWidget {
  const PhotoListPage({super.key});

  @override
  State<PhotoListPage> createState() => _PhotoListPageState();
}

class _PhotoListPageState extends State<PhotoListPage> {
  final _folderAccess = FolderAccess();
  FolderEntry? _folder;
  List<DcimFile> _files = [];
  bool _loading = false;
  String? _error;

  Future<void> _pickFolder() async {
    final folder = await _folderAccess.pickFolder();
    if (folder == null) return;
    setState(() {
      _folder = folder;
      _files = [];
      _loading = true;
      _error = null;
    });
    try {
      final files = await _folderAccess.listDcimFiles(folder);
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
    return ListView.builder(
      itemCount: _files.length,
      itemBuilder: (context, index) => ListTile(
        title: Text(_files[index].name),
        subtitle: Text(_files[index].folderName),
      ),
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
