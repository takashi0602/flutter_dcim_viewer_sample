import Flutter
import UIKit
import UniformTypeIdentifiers

/// Pigeon で定義した FolderAccessApi の iOS 実装。
///
/// UIDocumentPickerViewController でフォルダを選んでもらい、
/// startAccessingSecurityScopedResource() してから中を読む。
/// カメラのカードを壊さないよう、読み取りしかしない。
@MainActor
final class FolderAccess: NSObject, FolderAccessApi {
  init(viewController: @escaping () -> UIViewController?) {
    self.viewController = viewController
  }

  private let viewController: () -> UIViewController?

  /// 選ばれたフォルダ。ファイルの id は、ここからの相対パス
  private var rootURL: URL?

  private var pickContinuation: CheckedContinuation<URL?, Never>?

  func pickFolder() async throws -> FolderEntry? {
    guard let viewController = viewController() else { return nil }
    guard let url = await presentPicker(on: viewController) else { return nil }
    rootURL = url
    return FolderEntry(
      id: "", name: url.lastPathComponent, isDirectory: true, size: 0, modifiedAtMillis: 0)
  }

  func listDirectory(directoryId: String) async throws -> [FolderEntry] {
    try await withRoot { root in
      let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
      let urls = try FileManager.default.contentsOfDirectory(
        at: try Self.url(of: directoryId, in: root),
        includingPropertiesForKeys: keys,
        options: .skipsHiddenFiles)
      return try urls.map { url in
        let values = try url.resourceValues(forKeys: Set(keys))
        let name = url.lastPathComponent
        return FolderEntry(
          id: directoryId.isEmpty ? name : "\(directoryId)/\(name)",
          name: name,
          isDirectory: values.isDirectory ?? false,
          size: Int64(values.fileSize ?? 0),
          modifiedAtMillis: Int64(
            (values.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000))
      }
    }
  }

  func readBytes(fileId: String, offset: Int64, length: Int64) async throws
    -> FlutterStandardTypedData
  {
    let data = try await withRoot { root in
      let handle = try FileHandle(forReadingFrom: try Self.url(of: fileId, in: root))
      defer { try? handle.close() }
      try handle.seek(toOffset: UInt64(offset))
      return try handle.read(upToCount: Int(length)) ?? Data()
    }
    return FlutterStandardTypedData(bytes: data)
  }

  /// 選ばれたフォルダへのアクセスを始めてから work を実行し、終わったら止める。
  /// ファイルの読み込みでメインスレッドを止めないよう、別スレッドで実行する。
  private func withRoot<T: Sendable>(_ work: @escaping @Sendable (URL) throws -> T)
    async throws -> T
  {
    guard let root = rootURL else {
      throw PigeonError(code: "no_folder", message: "フォルダが選ばれていません", details: nil)
    }
    return try await Task.detached {
      // 外付けドライブなど、アプリの外にあるフォルダは、これを呼ばないと読めない
      let accessing = root.startAccessingSecurityScopedResource()
      defer { if accessing { root.stopAccessingSecurityScopedResource() } }
      return try work(root)
    }.value
  }

  nonisolated private static func url(of id: String, in root: URL) throws -> URL {
    guard !id.split(separator: "/").contains("..") else {
      throw PigeonError(code: "invalid_id", message: "不正な id です: \(id)", details: nil)
    }
    return id.isEmpty ? root : root.appendingPathComponent(id)
  }

  private func presentPicker(on viewController: UIViewController) async -> URL? {
    finishPicking(nil)
    return await withCheckedContinuation { continuation in
      pickContinuation = continuation
      // コピーではなく、元のフォルダそのものを開く
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
      picker.delegate = self
      picker.presentationController?.delegate = self
      viewController.present(picker, animated: true)
    }
  }

  private func finishPicking(_ url: URL?) {
    pickContinuation?.resume(returning: url)
    pickContinuation = nil
  }
}

extension FolderAccess: UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finishPicking(urls.first)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishPicking(nil)
  }

  // シートを下にスワイプして閉じられたとき
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finishPicking(nil)
  }
}
