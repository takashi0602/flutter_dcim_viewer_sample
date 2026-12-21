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
  String toString() =>
      'DCIM フォルダが見つかりません。\n「カードを選ぶ」から、カードそのもの（DCIM と PRIVATE が見える場所）を選び直してください';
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

  /// 選ばれたフォルダから DCIM を探し、その下の JPEG と ARW をフォルダごとに返す。
  /// カードのルートが選ばれたときは、その中の DCIM を使う。
  /// 番号の大きい（新しい）フォルダから返すので、最近の写真から並べられる
  Stream<List<DcimFile>> listDcimFiles(FolderEntry picked) async* {
    bool isDcim(FolderEntry e) =>
        e.isDirectory && e.name.toUpperCase() == 'DCIM';
    final dcim = isDcim(picked)
        ? picked
        : (await _api.listDirectory(picked.id)).where(isDcim).firstOrNull;
    if (dcim == null) throw const DcimNotFoundException();
    yield* _collect(dcim);
  }

  Stream<List<DcimFile>> _collect(FolderEntry folder) async* {
    final entries = await _api.listDirectory(folder.id);
    final files = [
      for (final entry in entries)
        if (!entry.isDirectory) DcimFile(entry, folderName: folder.name),
    ].where((file) => _photoExtensions.contains(file.extension)).toList();
    if (files.isNotEmpty) yield files;

    final subfolders = entries.where((entry) => entry.isDirectory).toList()
      ..sort((a, b) => b.name.compareTo(a.name));
    for (final subfolder in subfolders) {
      yield* _collect(subfolder);
    }
  }

  /// ファイルの offset から length バイトを読む（length を省くと最後まで）
  Future<Uint8List> read(DcimFile file, {int offset = 0, int? length}) =>
      _api.readBytes(file.entry.id, offset, length ?? file.entry.size - offset);
}
