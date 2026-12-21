import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'arw_preview.dart';
import 'exif_info.dart';
import 'folder_access.dart';
import 'photo.dart';

/// サムネイルと EXIF を、必要になったときにカードから読むクラス。
///
/// 全ファイルを最初に読むことはしない。一覧で画面に出たセルの分だけ読み、
/// 読んだ結果はメモリにキャッシュする（画像は ImageCache、EXIF はこのクラス）。
class PhotoLoader {
  PhotoLoader(this._folderAccess);

  final FolderAccess _folderAccess;

  /// JPEG の EXIF を読むためにファイルの先頭から読む量
  static const _jpegHeadSize = 128 * 1024;

  /// ARW の IFD と EXIF を読むためにファイルの先頭から読む量。
  /// α7 IV / α7C II の ARW では、先頭 140KB ほどに収まっていた
  static const _arwHeadSize = 256 * 1024;

  /// IFD から JPEG が見つからなかったときに、FFD8〜FFD9 を探す範囲
  static const _scanSize = 8 * 1024 * 1024;

  /// これより小さい埋め込み JPEG（160×120 のサムネイル）は、一覧には粗すぎる
  static const _minThumbnailSize = 64 * 1024;

  final _exifCache = <String, Future<ExifInfo>>{};
  final _arwCache = <String, Future<_Arw>>{};

  /// カード（USB）からの読み込みを同時に 3 つまでに絞る
  final _limiter = _ReadLimiter(3);

  /// RAW があれば ARW から読む（サムネイルのために先頭を読むので、ついでに取れる）
  Future<ExifInfo> exif(Photo photo) =>
      _exifCache[photo.id] ??= switch ((photo.raw, photo.jpeg)) {
        (final raw?, _) => _arw(raw).then((arw) => arw.exif),
        (_, final jpeg?) => _read(
          jpeg,
          length: min(_jpegHeadSize, jpeg.entry.size),
        ).then(readExifInfo),
        _ => throw StateError('ファイルがありません'),
      };

  /// サムネイルにする JPEG のバイト列。
  /// RAW があれば埋め込みプレビュー（RAW 現像はしない）、なければ JPEG そのもの。
  /// プレビューは 500KB ほどなので、10MB ほどある JPEG より速く読める
  Future<Uint8List> thumbnailJpeg(Photo photo) =>
      switch ((photo.raw, photo.jpeg)) {
        (final raw?, _) => _readArwJpeg(
          raw,
          (jpegs) => jpegs.firstWhere(
            (j) => j.length >= _minThumbnailSize,
            orElse: () => jpegs.last,
          ),
        ),
        (_, final jpeg?) => _read(jpeg),
        _ => throw StateError('ファイルがありません'),
      };

  /// 詳細画面に大きく出す JPEG のバイト列。
  /// JPEG があればそれ（カメラが仕上げた画像）、RAW だけなら一番大きい埋め込み JPEG
  Future<Uint8List> fullJpeg(Photo photo) => switch ((photo.jpeg, photo.raw)) {
    (final jpeg?, _) => _read(jpeg),
    (_, final raw?) => _readArwJpeg(raw, (jpegs) => jpegs.last),
    _ => throw StateError('ファイルがありません'),
  };

  Future<Uint8List> _readArwJpeg(
    DcimFile raw,
    JpegRange Function(List<JpegRange> jpegs) pick,
  ) async {
    final arw = await _arw(raw);
    if (arw.jpegs.isEmpty) throw StateError('${raw.name} に JPEG がありません');
    final jpeg = pick(arw.jpegs);
    final bytes = await _read(raw, offset: jpeg.offset, length: jpeg.length);
    // 縦位置の写真が横向きに出ないよう、ARW 本体の向きを書き足す
    return withOrientation(bytes, arw.exif.orientation);
  }

  /// ARW の先頭だけを読み、EXIF と埋め込み JPEG の位置を取り出す
  Future<_Arw> _arw(DcimFile file) => _arwCache[file.entry.id] ??= () async {
    final head = await _read(file, length: min(_arwHeadSize, file.entry.size));
    var jpegs = findEmbeddedJpegs(head);
    if (jpegs.isEmpty) {
      // 予備：先頭の数 MB から JPEG を探す。重いので Isolate で
      final bytes = await _read(file, length: min(_scanSize, file.entry.size));
      jpegs = await Isolate.run(() => scanJpegs(bytes));
    }
    return (exif: await readExifInfo(head), jpegs: jpegs);
  }();

  Future<Uint8List> _read(DcimFile file, {int offset = 0, int? length}) =>
      _limiter.run(
        () => _folderAccess.read(file, offset: offset, length: length),
      );
}

typedef _Arw = ({ExifInfo exif, List<JpegRange> jpegs});

/// 一覧のサムネイル。表示する大きさ（論理 240px × 画面の倍率）まで縮めてデコードする
ImageProvider thumbnailImage(PhotoLoader loader, Photo photo) => ResizeImage(
  PhotoImage(loader, photo),
  width: 480,
  height: 480,
  policy: .fit,
);

/// 詳細画面の画像。長い辺が maxSize ピクセルに収まるよう縮めてデコードする
ImageProvider fullImage(PhotoLoader loader, Photo photo, int maxSize) =>
    ResizeImage(
      PhotoImage(loader, photo, full: true),
      width: maxSize,
      height: maxSize,
      policy: .fit,
    );

/// カードの写真を、画面に出るときに読み込む ImageProvider。
///
/// ResizeImage で包んで大きさを指定すると、デコードするときに縮小される。
/// ImageCache に載るので、スクロールして戻っても読み直さない。
class PhotoImage extends ImageProvider<PhotoImage> {
  const PhotoImage(this.loader, this.photo, {this.full = false});

  final PhotoLoader loader;
  final Photo photo;

  /// true なら詳細画面用の大きい画像、false なら一覧のサムネイル
  final bool full;

  @override
  Future<PhotoImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PhotoImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _decode(decode), scale: 1);

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final bytes = await (full
        ? loader.fullJpeg(photo)
        : loader.thumbnailJpeg(photo));
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is PhotoImage &&
      other.loader == loader &&
      other.photo.id == photo.id &&
      other.full == full;

  @override
  int get hashCode => Object.hash(loader, photo.id, full);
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
