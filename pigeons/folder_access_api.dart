// Pigeon の定義。次のコマンドで Dart と Swift のコードを生成する。
//
//   dart run pigeon --input pigeons/folder_access_api.dart
//
// Dart 側からは OS の違いが見えないようにしておく。
// - ファイルはパスではなく id で指す（iOS は選んだフォルダからの相対パス、
//   Android なら content:// の URI を入れる想定）。Dart 側は id の中身を解釈しない
// - 中身はバイト列で受け渡す（content:// は dart:io の File では開けないため）
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/folder_access_api.g.dart',
    swiftOut: 'ios/Runner/FolderAccessApi.g.swift',
    dartPackageName: 'flutter_dcim_viewer_sample',
  ),
)
/// フォルダの中の 1 項目（ファイルまたはフォルダ）
class FolderEntry {
  FolderEntry({
    required this.id,
    required this.name,
    required this.isDirectory,
    required this.size,
    required this.modifiedAtMillis,
  });

  String id;

  /// ファイル名（例：DSC00001.ARW）
  String name;

  bool isDirectory;

  /// バイト数。フォルダは 0
  int size;

  /// 更新日時（UNIX エポックからのミリ秒）
  int modifiedAtMillis;
}

@HostApi()
abstract class FolderAccessApi {
  /// フォルダを選んでもらう。キャンセルされたら null
  @async
  FolderEntry? pickFolder();

  /// フォルダ直下の項目を返す
  @async
  List<FolderEntry> listDirectory(String directoryId);

  /// ファイルの offset から最大 length バイトを読む。
  /// ARW は 1 枚数十 MB あるので、必要なところだけ読めるようにしておく
  @async
  Uint8List readBytes(String fileId, int offset, int length);
}
