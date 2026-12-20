import Foundation
import Photos
import SwiftUI

enum Decision: String, Codable {
    case keep
    case pendingDelete
    case superLike
}

enum PhotoScope: String, CaseIterable, Identifiable {
    case all
    case screenshots

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部照片"
        case .screenshots: return "螢幕截圖"
        }
    }
}

@MainActor
final class PhotoStore: NSObject, ObservableObject {
    @Published var authorizationStatus: PHAuthorizationStatus =
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var decisions: [String: Decision] = [:]
    @Published var scope: PhotoScope = .all
    @Published var oldestFirst: Bool = true {
        didSet { reload() }
    }
    @Published private(set) var isDeleting = false
    @Published var errorMessage: String?
    @Published private(set) var canUndo = false

    private var undoStack: [(identifier: String, previous: Decision?)] = []
    private var reloadTask: Task<Void, Never>?
    private let decisionsKey = "photoSwipeDecisions.v2"

    override init() {
        super.init()
        loadDecisions()
        PHPhotoLibrary.shared().register(self)
        if authorizationStatus == .authorized || authorizationStatus == .limited {
            reload()
        }
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    // MARK: - Derived lists

    private func matchesScope(_ asset: PHAsset) -> Bool {
        switch scope {
        case .all:
            return true
        case .screenshots:
            return asset.mediaSubtypes.contains(.photoScreenshot)
        }
    }

    var scopedAssets: [PHAsset] {
        assets.filter(matchesScope)
    }

    /// Photos that still need a decision, in display order.
    var queueAssets: [PHAsset] {
        scopedAssets.filter { decisions[$0.localIdentifier] == nil }
    }

    var pendingDeleteAssets: [PHAsset] {
        assets.filter { decisions[$0.localIdentifier] == .pendingDelete }
    }

    var superLikeAssets: [PHAsset] {
        assets.filter { decisions[$0.localIdentifier] == .superLike }
    }

    var keptCount: Int {
        assets.filter { decisions[$0.localIdentifier] == .keep }.count
    }

    var reviewedInScopeCount: Int {
        scopedAssets.filter { decisions[$0.localIdentifier] != nil }.count
    }

    // MARK: - Authorization and loading

    func requestAccess() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.authorizationStatus = status
                if status == .authorized || status == .limited {
                    self.reload()
                }
            }
        }
    }

    func refreshAuthorizationStatus() {
        let newStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard newStatus != authorizationStatus else { return }
        authorizationStatus = newStatus
        if newStatus == .authorized || newStatus == .limited {
            reload()
        }
    }

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.reload()
        }
    }

    func reload() {
        guard authorizationStatus == .authorized || authorizationStatus == .limited else {
            return
        }
        let options = PHFetchOptions()
        options.sortDescriptors = [
            NSSortDescriptor(key: "creationDate", ascending: oldestFirst)
        ]
        options.includeHiddenAssets = false
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var fetched: [PHAsset] = []
        fetched.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            fetched.append(asset)
        }
        assets = fetched
    }

    // MARK: - Decisions

    func decide(_ asset: PHAsset, _ decision: Decision) {
        let previous = decisions[asset.localIdentifier]
        undoStack.append((asset.localIdentifier, previous))
        canUndo = true
        decisions[asset.localIdentifier] = decision
        saveDecisions()
        syncSuperLikeAlbum(asset, wasSuperLike: previous == .superLike, isSuperLike: decision == .superLike)
    }

    /// Remove a decision so the photo returns to the swipe queue.
    func clearDecision(_ asset: PHAsset) {
        let previous = decisions[asset.localIdentifier]
        undoStack.append((asset.localIdentifier, previous))
        canUndo = true
        decisions.removeValue(forKey: asset.localIdentifier)
        saveDecisions()
        syncSuperLikeAlbum(asset, wasSuperLike: previous == .superLike, isSuperLike: false)
    }

    func undo() {
        guard let last = undoStack.popLast() else { return }
        let current = decisions[last.identifier]
        if let previous = last.previous {
            decisions[last.identifier] = previous
        } else {
            decisions.removeValue(forKey: last.identifier)
        }
        canUndo = !undoStack.isEmpty
        saveDecisions()
        if let asset = assets.first(where: { $0.localIdentifier == last.identifier }) {
            syncSuperLikeAlbum(asset, wasSuperLike: current == .superLike, isSuperLike: last.previous == .superLike)
        }
    }

    // MARK: - Super-like album

    static let superLikeAlbumTitle = "超級喜歡"

    /// Keep the "超級喜歡" album in the Photos app in sync with super-like
    /// decisions. Adding a photo to an album does not copy it or use extra
    /// iCloud storage; it is just a grouping.
    private func syncSuperLikeAlbum(_ asset: PHAsset, wasSuperLike: Bool, isSuperLike: Bool) {
        guard wasSuperLike != isSuperLike else { return }
        Task { [self] in
            let album = isSuperLike ? await ensureSuperLikeAlbum() : fetchSuperLikeAlbum()
            guard let album else { return }
            PHPhotoLibrary.shared().performChanges {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                if isSuperLike {
                    request.addAssets([asset] as NSArray)
                } else {
                    request.removeAssets([asset] as NSArray)
                }
            } completionHandler: { [weak self] success, _ in
                if !success {
                    Task { @MainActor in
                        self?.errorMessage = "「超級喜歡」相簿同步失敗，照片本身沒有被刪除或移動。"
                    }
                }
            }
        }
    }

    private func fetchSuperLikeAlbum() -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", Self.superLikeAlbumTitle)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
    }

    private func ensureSuperLikeAlbum() async -> PHAssetCollection? {
        if let existing = fetchSuperLikeAlbum() { return existing }
        var placeholderID: String?
        let success: Bool = await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Self.superLikeAlbumTitle)
                placeholderID = request.placeholderForCreatedAssetCollection.localIdentifier
            } completionHandler: { success, _ in
                continuation.resume(returning: success)
            }
        }
        guard success, let placeholderID else { return fetchSuperLikeAlbum() }
        return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [placeholderID], options: nil).firstObject
    }

    /// Forget all keep / super-like / pending marks. This never deletes or
    /// restores any photo; it only resets this app's own progress.
    func resetProgress() {
        decisions = [:]
        undoStack = []
        canUndo = false
        saveDecisions()
    }

    private func loadDecisions() {
        guard let data = UserDefaults.standard.data(forKey: decisionsKey),
              let decoded = try? JSONDecoder().decode([String: Decision].self, from: data)
        else { return }
        decisions = decoded
    }

    private func saveDecisions() {
        if let data = try? JSONEncoder().encode(decisions) {
            UserDefaults.standard.set(data, forKey: decisionsKey)
        }
    }

    // MARK: - Deletion

    /// Actually delete the pending photos through PhotoKit. iOS shows its own
    /// confirmation alert; if the user cancels there, nothing is deleted and
    /// the pending list is kept. Returns a user-facing result message.
    func deletePendingPhotos() async -> String {
        let pending = pendingDeleteAssets
        guard !pending.isEmpty, !isDeleting else { return "沒有待刪除的照片。" }
        isDeleting = true
        defer { isDeleting = false }

        // Re-fetch fresh asset objects and separate out photos this app is
        // not allowed to delete (synced from a computer, or added by someone
        // else to a shared library). One undeletable photo would otherwise
        // fail the whole batch forever.
        let identifiers = pending.map(\.localIdentifier)
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var deletable: [PHAsset] = []
        var undeletableIDs: [String] = []
        fetched.enumerateObjects { asset, _, _ in
            if asset.canPerform(.delete) {
                deletable.append(asset)
            } else {
                undeletableIDs.append(asset.localIdentifier)
            }
        }
        let missingIDs = identifiers.filter { id in
            !deletable.contains { $0.localIdentifier == id } && !undeletableIDs.contains(id)
        }

        var notes: [String] = []
        if !undeletableIDs.isEmpty {
            notes.append("有 \(undeletableIDs.count) 張照片無法由 App 刪除（例如從電腦同步進來、或共享圖庫中別人加入的照片），已從待刪除清單移除，請在「照片」App 或電腦上處理。")
        }
        for id in undeletableIDs + missingIDs {
            decisions.removeValue(forKey: id)
        }
        if !undeletableIDs.isEmpty || !missingIDs.isEmpty {
            saveDecisions()
        }

        guard !deletable.isEmpty else {
            reload()
            return notes.joined(separator: "\n")
        }

        let outcome: (success: Bool, error: Error?) = await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(deletable as NSArray)
            } completionHandler: { success, error in
                continuation.resume(returning: (success, error))
            }
        }

        if outcome.success {
            for asset in deletable {
                decisions.removeValue(forKey: asset.localIdentifier)
            }
            let deletedIDs = Set(deletable.map(\.localIdentifier))
            undoStack.removeAll { deletedIDs.contains($0.identifier) }
            canUndo = !undoStack.isEmpty
            saveDecisions()
            reload()
            notes.insert("已刪除 \(deletable.count) 張。照片會先進「最近刪除」；若 iCloud 用量已超過上限，則可能已立即永久刪除。iCloud 空間釋出可能需要一點同步時間。", at: 0)
        } else {
            notes.insert("沒有刪除任何照片（你可能在系統確認視窗按了取消，或發生錯誤：\(outcome.error?.localizedDescription ?? "未知錯誤")）。待刪除清單還保留著，可以再試一次。", at: 0)
        }
        return notes.joined(separator: "\n")
    }
}

extension PhotoStore: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            // Debounce: iCloud sync can fire many changes in a row, and
            // reloading the whole library for each one would stutter the UI.
            self?.scheduleReload()
        }
    }
}
