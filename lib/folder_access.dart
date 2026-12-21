import 'dart:typed_data';

import 'folder_access_api.g.dart';

export 'folder_access_api.g.dart' show FolderEntry;

/// DCIM の中の写真ファイル（JPEG か ARW）
class DcimFile {
  const DcimFile(this.entry, {required this.folderName});

  final FolderEntry entry;

  /// 入っているフォルダの名前（例：100MSDCF）
  final String folderName;

  String get name => entry.name;

  /// 拡張子（大文字）。例：ARW
  String get extension =>
      name.substring(name.lastIndexOf('.') + 1).toUpperCase();

  /// 拡張子を除いた名前。例：DSC00001
  String get baseName => name.substring(0, name.lastIndexOf('.'));
}

class DcimNotFoundException implements Exception {
  const DcimNotFoundException();

  @override
  String toString() => 'DCIM フォルダが見つかりません。カードの DCIM フォルダか、カードそのものを選んでください';
}

/// カードのフォルダを読むクラス。
///
/// ネイティブ側（Pigeon）は「選ぶ」「並べる」「読む」の 3 つだけにして、
/// DCIM を探す・サブフォルダを辿るといった判断は Dart 側でする。
/// Android を足すときも、ネイティブ側の 3 つを書くだけで済む。
class FolderAccess {
  final _api = FolderAccessApi();

  static const _photoExtensions = {'JPG', 'JPEG', 'ARW'};

  /// フォルダを選んでもらう。キャンセルされたら null
  Future<FolderEntry?> pickFolder() => _api.pickFolder();

  /// 選ばれたフォルダから DCIM を探し、その下の JPEG と ARW を集める。
  /// カードのルートが選ばれたときは、その中の DCIM を使う。
  Future<List<DcimFile>> listDcimFiles(FolderEntry picked) async {
    bool isDcim(FolderEntry e) =>
        e.isDirectory && e.name.toUpperCase() == 'DCIM';
    final dcim = isDcim(picked)
        ? picked
        : (await _api.listDirectory(picked.id)).where(isDcim).firstOrNull;
    if (dcim == null) throw const DcimNotFoundException();

    final files = <DcimFile>[];
    await _collect(dcim, files);
    return files;
  }

  Future<void> _collect(FolderEntry folder, List<DcimFile> out) async {
    for (final entry in await _api.listDirectory(folder.id)) {
      final file = DcimFile(entry, folderName: folder.name);
      if (entry.isDirectory) {
        await _collect(entry, out);
      } else if (_photoExtensions.contains(file.extension)) {
        out.add(file);
      }
    }
  }

  /// ファイルの offset から length バイトを読む（length を省くと最後まで）
  Future<Uint8List> read(DcimFile file, {int offset = 0, int? length}) =>
      _api.readBytes(file.entry.id, offset, length ?? file.entry.size - offset);
}
