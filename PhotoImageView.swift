import Photos
import SwiftUI
import UIKit

/// Loads a photo from the library (downloading the iCloud original if the
/// device only has an optimized copy) and displays it.
struct PhotoImageView: View {
    let asset: PHAsset
    var targetSize: CGSize = CGSize(width: 1200, height: 1200)
    var fill: Bool = false
    var allowsNetwork: Bool = true
    var onLoadStateChange: ((Bool) -> Void)? = nil

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID
    @State private var failed = false
    @State private var isDegraded = false

    var body: some View {
        Group {
            if let image {
                if fill {
                    // Constrain to the proposed size and clip the overflow,
                    // otherwise a wide photo stretches the whole layout
                    // wider than the screen.
                    GeometryReader { geo in
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            } else if failed {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.largeTitle)
                    Text("照片載入失敗，可能是網路問題。\n沒看到照片之前，請不要標記刪除。")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                    Button("重新載入") {
                        failed = false
                        load()
                    }
                    .buttonStyle(.bordered)
                }
                .foregroundStyle(.secondary)
                .padding()
            } else {
                ProgressView()
            }
        }
        .overlay(alignment: .topTrailing) {
            if isDegraded {
                Label("雲端載入中", systemImage: "icloud.and.arrow.down")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(8)
            }
        }
        .onAppear(perform: load)
        .onChange(of: asset.localIdentifier) { _, _ in
            image = nil
            failed = false
            isDegraded = false
            load()
        }
        .onDisappear {
            if requestID != PHInvalidImageRequestID {
                PHImageManager.default().cancelImageRequest(requestID)
            }
        }
    }

    private func load() {
        if requestID != PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = allowsNetwork
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        let requestedIdentifier = asset.localIdentifier
        requestID = PHImageManager.default().requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: fill ? .aspectFill : .aspectFit,
            options: options
        ) { result, info in
            DispatchQueue.main.async {
                // Ignore late callbacks for a photo that is no longer shown,
                // so an old image can never appear on the current card.
                guard requestedIdentifier == self.asset.localIdentifier else { return }
                if let result {
                    self.image = result
                    self.failed = false
                    let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) == true
                    self.isDegraded = degraded
                    // A blurry iCloud preview is enough to decide keep/delete;
                    // pending deletions are reviewed again before real deletion,
                    // so do not block swiping until the sharp image arrives.
                    self.onLoadStateChange?(true)
                } else if let info,
                          info[PHImageErrorKey] != nil,
                          (info[PHImageCancelledKey] as? Bool) != true {
                    self.failed = true
                    self.onLoadStateChange?(false)
                }
            }
        }
    }
}

extension PHAsset {
    var displayDateText: String {
        guard let creationDate else { return "日期不明" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: creationDate)
    }

    var badgeTexts: [String] {
        var badges: [String] = []
        if mediaSubtypes.contains(.photoScreenshot) { badges.append("截圖") }
        if mediaSubtypes.contains(.photoLive) { badges.append("Live Photo") }
        if mediaSubtypes.contains(.photoPanorama) { badges.append("全景") }
        if isFavorite { badges.append("最愛") }
        return badges
    }
}


/// Downloads upcoming photos from iCloud ahead of time so swiping does not
/// wait on each photo. Only ever called on the main thread.
enum ImagePrefetcher {
    private static let manager = PHCachingImageManager()
    private static var cachedIdentifiers: Set<String> = []
    private static var cachedAssets: [String: PHAsset] = [:]
    private static let targetSize = CGSize(width: 1200, height: 1200)

    static func prefetch(_ assets: [PHAsset]) {
        let wanted = Array(assets.prefix(15))
        let wantedIDs = Set(wanted.map(\.localIdentifier))
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast

        let removed = cachedIdentifiers.subtracting(wantedIDs)
        if !removed.isEmpty {
            let removedAssets = removed.compactMap { cachedAssets[$0] }
            manager.stopCachingImages(
                for: removedAssets,
                targetSize: targetSize,
                contentMode: .aspectFit,
                options: options
            )
            for id in removed { cachedAssets[id] = nil }
        }

        let added = wanted.filter { !cachedIdentifiers.contains($0.localIdentifier) }
        if !added.isEmpty {
            manager.startCachingImages(
                for: added,
                targetSize: targetSize,
                contentMode: .aspectFit,
                options: options
            )
            for asset in added { cachedAssets[asset.localIdentifier] = asset }
        }
        cachedIdentifiers = wantedIDs
    }
}
