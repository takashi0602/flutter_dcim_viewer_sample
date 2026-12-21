import 'dart:typed_data';

/// ファイルの中の JPEG の位置（offset から length バイト）
typedef JpegRange = ({int offset, int length});

/// ARW の先頭部分から、埋め込まれている JPEG の位置を探す。
///
/// ARW は TIFF と同じ作りで、IFD（タグの一覧）が鎖のようにつながっている。
/// JPEGInterchangeFormat（0x0201）と JPEGInterchangeFormatLength（0x0202）の
/// 2 つのタグが、埋め込み JPEG の位置と長さ。α7 IV の ARW では
/// IFD0 に 1616×1080 のプレビュー、IFD1 に 160×120 のサムネイル、
/// IFD2 にフルサイズの JPEG が入っていた。
///
/// IFD はファイルの先頭近くにまとまっているので、[head] には先頭部分だけを渡せばよい。
/// 見つかった JPEG を、小さい順に返す。
List<JpegRange> findEmbeddedJpegs(Uint8List head) {
  if (head.length < 8) return [];
  final data = ByteData.sublistView(head);
  final endian = switch ((head[0], head[1])) {
    (0x49, 0x49) => Endian.little, // "II"
    (0x4D, 0x4D) => Endian.big, // "MM"
    _ => null,
  };
  if (endian == null || data.getUint16(2, endian) != 42) return [];

  final jpegs = <JpegRange>[];
  final visited = <int>{};

  /// offset の IFD を読み、次の IFD の位置を返す（なければ 0）
  int readIfd(int offset) {
    if (offset + 2 > head.length || !visited.add(offset)) return 0;
    final count = data.getUint16(offset, endian);
    final end = offset + 2 + count * 12;
    if (end + 4 > head.length) return 0;

    int? jpegOffset, jpegLength;
    for (var entry = offset + 2; entry < end; entry += 12) {
      final tag = data.getUint16(entry, endian);
      final valueCount = data.getUint32(entry + 4, endian);
      final value = data.getUint32(entry + 8, endian);
      switch (tag) {
        case 0x0201:
          jpegOffset = value;
        case 0x0202:
          jpegLength = value;
        case 0x014A: // SubIFDs。1 つなら値そのもの、2 つ以上なら位置の配列を指す
          final subIfds = valueCount == 1
              ? [value]
              : [
                  for (var i = 0; i < valueCount; i++)
                    if (value + i * 4 + 4 <= head.length)
                      data.getUint32(value + i * 4, endian),
                ];
          subIfds.forEach(readIfd);
      }
    }
    if (jpegOffset != null && jpegLength != null && jpegLength > 0) {
      jpegs.add((offset: jpegOffset, length: jpegLength));
    }
    return data.getUint32(end, endian);
  }

  // IFD0 → IFD1 → IFD2 … と辿る
  for (var next = data.getUint32(4, endian); next != 0;) {
    next = readIfd(next);
  }
  return jpegs..sort((a, b) => a.length.compareTo(b.length));
}

/// IFD から見つからなかったときの予備：JPEG の始まり（FFD8）と終わり（FFD9）を探す。
///
/// 画像データの中にも FFD9 に見えるバイト列が出てくることがあるので、
/// セグメントを長さで飛ばしながら SOS（画像データの始まり）まで進み、そこから FFD9 を探す。
/// RAW の画像データ（ロスレス JPEG）も FFD8 で始まるので、SOF3 のものは除く。
/// 数 MB を調べるので、Isolate で呼ぶ。見つかった JPEG を、小さい順に返す。
List<JpegRange> scanJpegs(Uint8List bytes) {
  final jpegs = <JpegRange>[];
  var i = 0;
  while (i + 4 <= bytes.length) {
    if (bytes[i] != 0xFF || bytes[i + 1] != 0xD8 || bytes[i + 2] != 0xFF) {
      i++;
      continue;
    }
    final end = _jpegEnd(bytes, i);
    if (end == null) {
      i++;
      continue;
    }
    jpegs.add((offset: i, length: end - i));
    i = end;
  }
  return jpegs..sort((a, b) => a.length.compareTo(b.length));
}

/// start から始まる JPEG の終わりの位置。普通の JPEG でなければ null
int? _jpegEnd(Uint8List bytes, int start) {
  var pos = start + 2;
  var isPhoto = false;
  while (pos + 4 <= bytes.length && bytes[pos] == 0xFF) {
    final marker = bytes[pos + 1];
    // SOF0（ベースライン）・SOF1・SOF2（プログレッシブ）なら普通の写真
    if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) isPhoto = true;
    if (marker == 0xC3) return null; // ロスレス JPEG（RAW の画像データ）
    pos += 2 + (bytes[pos + 2] << 8 | bytes[pos + 3]);
    if (marker != 0xDA) continue;

    // SOS の後ろは画像データ。FFD9 が出てきたところが終わり
    if (!isPhoto) return null;
    for (var j = pos; j + 1 < bytes.length; j++) {
      if (bytes[j] == 0xFF && bytes[j + 1] == 0xD9) return j + 2;
    }
    return null;
  }
  return null;
}
