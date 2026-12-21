import 'folder_access.dart';

/// 一覧の 1 枚。同じフォルダの同じ名前の JPEG と ARW は、1 枚にまとめる
class Photo {
  Photo({this.jpeg, this.raw}) : assert(jpeg != null || raw != null);

  final DcimFile? jpeg;
  final DcimFile? raw;

  DcimFile get _file => (jpeg ?? raw)!;

  /// 例：100MSDCF/DSC00001
  String get id => '${_file.folderName}/${_file.baseName}';

  /// 例：DSC00001
  String get name => _file.baseName;

  /// バッジに出す種類
  String get kind => switch ((jpeg, raw)) {
    (_?, _?) => 'RAW+JPEG',
    (_?, null) => 'JPEG',
    _ => 'RAW',
  };

  int get modifiedAtMillis => _file.entry.modifiedAtMillis;
}

/// JPEG と ARW を同じフォルダの同じ名前ごとにまとめ、撮影日時の新しい順に並べる
List<Photo> groupPhotos(List<DcimFile> files) {
  final jpegs = <String, DcimFile>{};
  final raws = <String, DcimFile>{};
  for (final file in files) {
    final key = '${file.folderName}/${file.baseName}';
    (file.extension == 'ARW' ? raws : jpegs)[key] = file;
  }
  return [
      for (final key in {...jpegs.keys, ...raws.keys})
        Photo(jpeg: jpegs[key], raw: raws[key]),
    ]
    // EXIF の撮影日時を読むには全ファイルを開く必要があるので、
    // カメラが撮影時に書き込む更新日時で並べる
    ..sort((a, b) => b.modifiedAtMillis.compareTo(a.modifiedAtMillis));
}
