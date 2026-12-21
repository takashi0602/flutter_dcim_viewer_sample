# flutter_dcim_viewer_sample

カメラを USB-C で iPad に直結し、SD カードの中の写真を Flutter で一覧・EXIF 表示するサンプルです。

[Flutter Advent Calendar 2026](https://qiita.com/advent-calendar/2026/flutter) の 22 日目の記事用に作りました。

- 記事：[カメラで撮った写真を iPad で見る Flutter アプリを作る](https://semi.uyupun.tech/presentations/2026/12-22/takashi/)

## できること

- カードを選ぶと、`DCIM` の中をサブフォルダまで辿って JPEG（.JPG）と RAW（.ARW）を一覧にする。番号の大きい（新しい）フォルダから、見つかった分から順に表示する
- 同じ名前の JPEG と ARW は 1 枚にまとめ、「RAW+JPEG」のバッジを付ける
- サムネイルは、JPEG は縮小して、ARW は**埋め込みプレビュー JPEG を取り出して**表示する（RAW 現像はしない）
- 縦位置で撮った写真も縦に表示する。ARW の埋め込みプレビューには向きの情報がないので、ARW 本体に書かれた向きを JPEG に書き足してからデコードする
- シャッタースピード・F値・ISO 感度・焦点距離・レンズ名・撮影日時を、一覧に小さく、詳細画面で全部表示する
- カードは**読み取りのみ**（書き込み・削除・移動はしない）

動作対象は iPad（iPadOS）だけです。

## ファイル構成

```
pigeons/folder_access_api.dart   Pigeon の定義（Dart と Swift のコードを生成する）
ios/Runner/FolderAccess.swift    フォルダの選択・列挙・読み込み（iOS）
lib/
  folder_access.dart             DCIM を探してサブフォルダを辿る
  exif_info.dart                 EXIF を読む
  arw_preview.dart               ARW の埋め込み JPEG を探し、向きを書き足す
  photo.dart                     同じ名前の RAW と JPEG をまとめる
  photo_loader.dart              サムネイルと EXIF を必要なときに読み、キャッシュする
  photo_list_page.dart           一覧画面
  photo_detail_page.dart         詳細画面
  kind_badge.dart                「RAW+JPEG」などのバッジ
```

- 外付けドライブ（カメラのカード）の中を読むには、選ばれたフォルダの URL で `startAccessingSecurityScopedResource()` を呼ぶ必要があります。そのため、フォルダの選択・列挙・読み込みは [Pigeon](https://pub.dev/packages/pigeon) で iOS 側に書いています
- Dart から見えるのは「フォルダを選ぶ」「フォルダの中身を返す」「ファイルの一部をバイト列で返す」の 3 つだけで、OS に依存しない形にしています
- ARW は 1 枚数十 MB あるので全体は読まず、先頭（IFD と EXIF）と、使う埋め込み JPEG の部分だけを読みます
- EXIF は [exif](https://pub.dev/packages/exif) パッケージで読みます

## 動かし方

### 必要なもの

- Flutter 3.50.3（stable）
- Xcode
- iPad（USB-C）と、USB-C でつなげるカメラ（Sony α7 V を想定）

### カメラの設定（Sony α7 V の場合）

- USB 接続モード：**マスストレージ（MSC）**
- USB LUN 設定：**シングル**
- リモート撮影：**切**
- 写真はスロット 1 のカードに記録する

カメラを iPad につなぐと、カードが外付けドライブとして見えるようになります。

1. アプリの「カードを選ぶ」を押す
2. 左の「場所」に出るカードを選ぶ
3. `DCIM` と `PRIVATE` のフォルダが見えたら、そのまま右上の「開く」を押す（`DCIM` を開いた状態で「開く」を押しても読めます）

### Personal Team（無料）で署名して iPad に入れる

Apple Developer Program に入っていなくても、Xcode の Personal Team で実機に入れられます。

1. `flutter pub get`
2. `open ios/Runner.xcworkspace` で Xcode を開く
3. Runner ターゲットの「Signing & Capabilities」で、Team に自分の Personal Team を選ぶ
   - Bundle ID が他と被ると署名できません。そのときは `io.github.takashi0602.flutterDcimViewerSample` を自分のものに変えてください
   - Capability は何も追加していません
4. iPad をつないで `flutter run`
5. 初回は iPad の「設定 > 一般 > VPN とデバイス管理」で、自分の開発者 App を信頼する

Personal Team で入れたアプリは 7 日で期限が切れるので、そのたびに入れ直してください。

### Pigeon のコードを作り直すとき

`pigeons/folder_access_api.dart` を変えたら、次のコマンドで Dart と Swift のコードを生成し直します（Dart のコードは整形してからコミットしています）。

```sh
dart run pigeon --input pigeons/folder_access_api.dart
dart format lib/folder_access_api.g.dart
```

## やっていないこと

- Android・macOS の実装（使っているパッケージは Android にも対応しています）
- RAW 現像、画像の編集、カードへの書き込み
- 動画（一覧にも出しません）
- 写真ライブラリへの取り込み
