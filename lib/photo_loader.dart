import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'exif_info.dart';
import 'folder_access.dart';

/// サムネイルと EXIF を、必要になったときにカードから読むクラス。
///
/// 全ファイルを最初に読むことはしない。一覧で画面に出たセルの分だけ読み、
/// 読んだ結果はメモリにキャッシュする（画像は ImageCache、EXIF はこのクラス）。
class PhotoLoader {
  PhotoLoader(this._folderAccess);

  final FolderAccess _folderAccess;

  /// EXIF を読むためにファイルの先頭から読む量
  static const _exifHeadSize = 128 * 1024;

  final _exifCache = <String, Future<ExifInfo>>{};

  /// カード（USB）からの読み込みを同時に 3 つまでに絞る
  final _limiter = _ReadLimiter(3);

  Future<ExifInfo> exif(DcimFile file) => _exifCache[file.entry.id] ??= _read(
    file,
    length: min(_exifHeadSize, file.entry.size),
  ).then(readExifInfo);

  /// サムネイルにする JPEG のバイト列
  Future<Uint8List> thumbnailJpeg(DcimFile file) => _read(file);

  Future<Uint8List> _read(DcimFile file, {int offset = 0, int? length}) =>
      _limiter.run(
        () => _folderAccess.read(file, offset: offset, length: length),
      );
}

/// カードの写真を、画面に出るときに読み込む ImageProvider。
///
/// ResizeImage で包んで大きさを指定すると、デコードするときに縮小される。
/// ImageCache に載るので、スクロールして戻っても読み直さない。
class PhotoImage extends ImageProvider<PhotoImage> {
  const PhotoImage(this.loader, this.file);

  final PhotoLoader loader;
  final DcimFile file;

  @override
  Future<PhotoImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PhotoImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _decode(decode), scale: 1);

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final bytes = await loader.thumbnailJpeg(file);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is PhotoImage &&
      other.loader == loader &&
      other.file.entry.id == file.entry.id;

  @override
  int get hashCode => Object.hash(loader, file.entry.id);
}

/// 同時に実行する数を絞る。待っている中では、後から頼まれたもの
/// （＝いま画面に出ているセル）を先に実行する。
class _ReadLimiter {
  _ReadLimiter(this._max);

  final int _max;
  int _running = 0;
  final _waiting = <Completer<void>>[];

  Future<T> run<T>(Future<T> Function() task) async {
    if (_running < _max) {
      _running++;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future; // 終わった人から枠を引き継ぐ
    }
    try {
      return await task();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeLast().complete();
      } else {
        _running--;
      }
    }
  }
}
