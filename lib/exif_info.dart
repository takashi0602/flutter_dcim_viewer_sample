import 'dart:typed_data';

import 'package:exif/exif.dart';

/// 一覧と詳細に出す EXIF（表示用の文字列）と、写真の向き
class ExifInfo {
  const ExifInfo({
    this.orientation = 1,
    this.takenAt,
    this.shutterSpeed,
    this.fNumber,
    this.iso,
    this.focalLength,
    this.lens,
    this.camera,
  });

  /// 向き（EXIF の Orientation）。1 が横位置、6 と 8 が縦位置
  final int orientation;

  /// 撮影日時（例：2026/12/21 09:30:15）
  final String? takenAt;

  /// シャッタースピード（例：1/250、0.5"）
  final String? shutterSpeed;

  /// F値（例：F2.8）
  final String? fNumber;

  /// ISO 感度（例：ISO 100）
  final String? iso;

  /// 焦点距離（例：35mm）
  final String? focalLength;

  /// レンズ名（例：FE 24-70mm F2.8 GM II）
  final String? lens;

  /// カメラ名（例：ILCE-7M5）
  final String? camera;

  /// 一覧に小さく出す 1 行（例：1/250  F2.8  ISO 100  35mm）
  String get summary =>
      [shutterSpeed, fNumber, iso, focalLength].nonNulls.join('  ');
}

/// ファイルの先頭のバイト列から EXIF を読む。
///
/// EXIF は JPEG でも ARW でもファイルの先頭近くにまとまっているので、
/// ファイル全体を読まなくてよい。
Future<ExifInfo> readExifInfo(Uint8List head) async {
  final tags = await readExifFromBytes(head);

  double? number(String key) => switch (tags[key]?.values.toList()) {
    [Ratio(:final numerator, :final denominator), ...] when denominator != 0 =>
      numerator / denominator,
    [final int value, ...] => value.toDouble(),
    _ => null,
  };
  String? text(String key) => switch (tags[key]?.printable.trim()) {
    final value? when value.isNotEmpty => value,
    _ => null,
  };

  // ISOSpeedRatings は 16 ビットなので、65535 を超える感度は書けない。
  // そのときは RecommendedExposureIndex に本当の値が入っている
  var iso = number('EXIF ISOSpeedRatings');
  if (iso == null || iso >= 65535) {
    iso = number('EXIF RecommendedExposureIndex') ?? iso;
  }
  final exposureTime = number('EXIF ExposureTime');
  final fNumber = number('EXIF FNumber');
  final focalLength = number('EXIF FocalLength');

  return ExifInfo(
    orientation: switch (tags['Image Orientation']?.values.toList()) {
      [final int value, ...] => value,
      _ => 1,
    },
    // "2026:12:21 09:30:15" → "2026/12/21 09:30:15"
    takenAt: text('EXIF DateTimeOriginal')
        ?.replaceFirst(':', '/')
        .replaceFirst(':', '/'),
    shutterSpeed: switch (exposureTime) {
      null || <= 0 => null,
      >= 0.3 => '${_format(exposureTime)}"',
      _ => '1/${_format(1 / exposureTime)}',
    },
    fNumber: fNumber == null ? null : 'F${_format(fNumber)}',
    iso: iso == null ? null : 'ISO ${iso.round()}',
    focalLength: focalLength == null ? null : '${_format(focalLength)}mm',
    lens: text('EXIF LensModel'),
    camera: text('Image Model'),
  );
}

/// 2.8 → "2.8"、35.0 → "35"、1/0.004 → "250"
String _format(double value) {
  final rounded = value >= 10
      ? value.roundToDouble()
      : (value * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}
