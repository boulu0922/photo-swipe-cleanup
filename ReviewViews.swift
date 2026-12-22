import Photos
import SwiftUI

// MARK: - Finish review (the "before you leave" confirmation)

struct FinishReviewView: View {
    @ObservedObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var resultMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summarySection

                    if store.pendingDeleteAssets.isEmpty {
                        Label("目前沒有待刪除的照片，可以安心離開。", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        warningSection
                        Text("待刪除照片（點縮圖可以把誤選的拿回來）")
                            .font(.headline)
                        AssetGrid(assets: store.pendingDeleteAssets) { asset in
                            guard !store.isDeleting else { return }
                            store.clearDecision(asset)
                        }
                    }

                    if let resultMessage {
                        Text(resultMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("結束整理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回整理") { dismiss() }
                        .disabled(store.isDeleting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomButtons
            }
            .interactiveDismissDisabled(store.isDeleting)
        }
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("目前累計整理結果")
                .font(.headline)
            Text("喜歡 \(store.keptCount) 張 · 待刪除 \(store.pendingDeleteAssets.count) 張 · 超級喜歡 \(store.superLikeAssets.count) 張")
                .foregroundStyle(.secondary)
        }
    }

    private var warningSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("確定要從 iCloud 刪除嗎？", systemImage: "icloud.slash")
                .font(.headline)
                .foregroundStyle(.red)
            Text("如果「iCloud 照片」有開啟，刪除會同步到 iCloud 和其他登入同一帳號的裝置，不能只刪手機、保留 iCloud。")
            Text("一般情況下，刪除的照片會先進「最近刪除」保留 30 天，而且不計入 iCloud 空間；但如果你的 iCloud 用量已經超過上限，照片可能會立即永久刪除、無法復原。第一次請先用少量照片測試。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var bottomButtons: some View {
        VStack(spacing: 10) {
            if !store.pendingDeleteAssets.isEmpty {
                Button(role: .destructive) {
                    Task { await performDelete() }
                } label: {
                    if store.isDeleting {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("確定刪除 \(store.pendingDeleteAssets.count) 張（iPhone 與 iCloud）")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(store.isDeleting)
            }
            Button("稍後再說，先離開") {
                dismiss()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .disabled(store.isDeleting)
            Text("選「稍後再說」不會刪除任何照片，待刪除清單會保留，下次打開 App 會再提醒你。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(.bar)
    }

    private func performDelete() async {
        resultMessage = await store.deletePendingPhotos()
    }
}

// MARK: - Pending delete tab

struct PendingDeleteView: View {
    @ObservedObject var store: PhotoStore
    @State private var showFinishReview = false
    @State private var selectedAsset: AssetSelection?

    var body: some View {
        NavigationStack {
            Group {
                if store.pendingDeleteAssets.isEmpty {
                    ContentUnavailableView(
                        "沒有要刪除的照片",
                        systemImage: "trash.slash",
                        description: Text("在「整理」頁左滑的照片會先放在這裡，確認後才會真的刪除。")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("共 \(store.pendingDeleteAssets.count) 張，尚未刪除。點照片可以檢查或拿回來。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            AssetGrid(assets: store.pendingDeleteAssets) { asset in
                                selectedAsset = AssetSelection(asset: asset)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("刪除")
            .toolbar {
                if !store.pendingDeleteAssets.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("確認刪除", role: .destructive) {
                            showFinishReview = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showFinishReview) {
                FinishReviewView(store: store)
            }
            .sheet(item: $selectedAsset) { selection in
                AssetDetailView(store: store, asset: selection.asset, context: .pendingDelete)
            }
        }
    }
}

// MARK: - Liked tab

struct LikedView: View {
    @ObservedObject var store: PhotoStore
    @State private var selectedAsset: AssetSelection?

    var body: some View {
        NavigationStack {
            Group {
                if store.keptAssets.isEmpty {
                    ContentUnavailableView(
                        "沒有「喜歡」的照片",
                        systemImage: "heart",
                        description: Text("在「整理」頁右滑的照片會放在這裡。滑錯了可以點照片，把它放回整理、改成刪除或超級喜歡。")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("共 \(store.keptAssets.count) 張。點照片可以放回整理，或改成刪除、超級喜歡。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            AssetGrid(assets: store.keptAssets) { asset in
                                selectedAsset = AssetSelection(asset: asset)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("喜歡")
            .sheet(item: $selectedAsset) { selection in
                AssetDetailView(store: store, asset: selection.asset, context: .liked)
            }
        }
    }
}

// MARK: - Super like tab

struct SuperLikeView: View {
    @ObservedObject var store: PhotoStore
    @State private var selectedAsset: AssetSelection?

    var body: some View {
        NavigationStack {
            Group {
                if store.superLikeAssets.isEmpty {
                    ContentUnavailableView(
                        "沒有「超級喜歡」的照片",
                        systemImage: "star",
                        description: Text("在「整理」頁上滑的照片會放在這裡，也會存進 iPhone 相簿的「超級喜歡」相簿。")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("共 \(store.superLikeAssets.count) 張。點照片可以改成喜歡、刪除，或放回整理清單。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            AssetGrid(assets: store.superLikeAssets) { asset in
                                selectedAsset = AssetSelection(asset: asset)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("超級喜歡")
            .sheet(item: $selectedAsset) { selection in
                AssetDetailView(store: store, asset: selection.asset, context: .superLike)
            }
        }
    }
}

// MARK: - Shared grid and detail

struct AssetGrid: View {
    let assets: [PHAsset]
    let onTap: (PHAsset) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(assets, id: \.localIdentifier) { asset in
                Button {
                    onTap(asset)
                } label: {
                    PhotoImageView(
                        asset: asset,
                        targetSize: CGSize(width: 300, height: 300),
                        fill: true,
                        allowsNetwork: false
                    )
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum AssetDetailContext {
    case pendingDelete
    case liked
    case superLike

    var navigationTitle: String {
        switch self {
        case .pendingDelete: return "刪除照片"
        case .liked: return "喜歡照片"
        case .superLike: return "超級喜歡照片"
        }
    }
}

struct AssetDetailView: View {
    @ObservedObject var store: PhotoStore
    let asset: PHAsset
    let context: AssetDetailContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                PhotoImageView(asset: asset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.92))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                Text("\(asset.displayDateText) · \(asset.pixelWidth) × \(asset.pixelHeight)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    Button {
                        store.clearDecision(asset)
                        dismiss()
                    } label: {
                        Label("放回整理", systemImage: "rectangle.stack")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)

                    if context != .pendingDelete {
                        Button {
                            store.decide(asset, .pendingDelete)
                            dismiss()
                        } label: {
                            Label("加入刪除", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }

                    if context != .liked {
                        Button {
                            store.decide(asset, .keep)
                            dismiss()
                        } label: {
                            Label("喜歡", systemImage: "heart.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }

                    if context != .superLike {
                        Button {
                            store.decide(asset, .superLike)
                            dismiss()
                        } label: {
                            Label("超級喜歡", systemImage: "star.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                    }
                }
                .controlSize(.large)
            }
            .padding()
            .navigationTitle(context.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }
}

struct AssetSelection: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}
