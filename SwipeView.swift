import Photos
import SwiftUI

struct SwipeView: View {
    @ObservedObject var store: PhotoStore
    @Binding var selectedTab: Int

    @State private var dragOffset: CGSize = .zero
    @State private var showFinishReview = false
    @State private var showResetConfirm = false
    @State private var currentImageReady = false

    private let swipeThreshold: CGFloat = 90

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                scopePicker
                progressText
                limitedBanner
                pendingBanner
                cardArea
                actionButtons
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
            .navigationTitle("照片滑滑整理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.undo()
                    } label: {
                        Label("復原", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!store.canUndo)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            store.oldestFirst.toggle()
                        } label: {
                            Label(
                                store.oldestFirst ? "改成最新優先" : "改成最舊優先",
                                systemImage: "arrow.up.arrow.down"
                            )
                        }
                        Button {
                            store.reload()
                        } label: {
                            Label("重新載入相簿", systemImage: "arrow.clockwise")
                        }
                        Divider()
                        Button(role: .destructive) {
                            showResetConfirm = true
                        } label: {
                            Label("重設整理進度", systemImage: "trash.slash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .onAppear {
                ImagePrefetcher.prefetch(store.queueAssets)
            }
            .onChange(of: store.queueAssets.first?.localIdentifier) { _, _ in
                ImagePrefetcher.prefetch(store.queueAssets)
            }
            .sheet(isPresented: $showFinishReview) {
                FinishReviewView(store: store)
            }
            .confirmationDialog(
                "重設整理進度？",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("重設", role: .destructive) {
                    store.resetProgress()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("這只會清除 App 裡「保留／待刪除／超級喜歡」的紀錄，不會刪除或復原任何照片。待刪除清單也會一起清空。")
            }
        }
    }

    private var scopePicker: some View {
        Picker("範圍", selection: $store.scope) {
            ForEach(PhotoScope.allCases) { scope in
                Text(scope.title).tag(scope)
            }
        }
        .pickerStyle(.segmented)
    }

    private var progressText: some View {
        let total = store.scopedAssets.count
        let reviewed = store.reviewedInScopeCount
        return VStack(spacing: 4) {
            ProgressView(value: total == 0 ? 0 : Double(reviewed) / Double(total))
            Text("已整理 \(reviewed) / \(total) 張 · 保留 \(store.keptCount) · 待刪除 \(store.pendingDeleteAssets.count) · 超級喜歡 \(store.superLikeAssets.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var limitedBanner: some View {
        if store.authorizationStatus == .limited {
            HStack {
                Image(systemName: "photo.badge.lock")
                Text("目前只有部分照片權限，只能整理你選取的照片。要整理整個相簿，請到「設定 → 隱私權與安全性 → 照片」改成「所有照片」。")
                    .font(.footnote)
                Spacer()
            }
            .padding(10)
            .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    @ViewBuilder
    private var pendingBanner: some View {
        if !store.pendingDeleteAssets.isEmpty {
            Button {
                selectedTab = 1
            } label: {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("有 \(store.pendingDeleteAssets.count) 張待刪除還沒確認，點這裡檢查")
                        .font(.footnote.bold())
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .padding(10)
                .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var cardArea: some View {
        let queue = store.queueAssets
        if let current = queue.first {
            ZStack {
                if queue.count > 1 {
                    cardView(asset: queue[1])
                        .scaleEffect(0.96)
                        .opacity(0.6)
                }
                cardView(asset: current)
                    .id(current.localIdentifier)
                    .offset(dragOffset)
                    .rotationEffect(.degrees(Double(dragOffset.width) / 18))
                    .gesture(dragGesture(for: current))
                    .overlay(alignment: .top) { decisionHint }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)
                Text(store.scopedAssets.isEmpty ? "這個範圍沒有照片" : "這個範圍都整理完了")
                    .font(.title3.bold())
                if !store.pendingDeleteAssets.isEmpty {
                    Text("還有 \(store.pendingDeleteAssets.count) 張待刪除，記得確認後才會真的刪除。")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Button("結束整理，檢查待刪除") {
                    showFinishReview = true
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        }
    }

    private func cardView(asset: PHAsset) -> some View {
        VStack(spacing: 0) {
            PhotoImageView(asset: asset, onLoadStateChange: { ready in
                if asset.localIdentifier == store.queueAssets.first?.localIdentifier {
                    currentImageReady = ready
                }
            })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.92))
            HStack(spacing: 8) {
                Text(asset.displayDateText)
                Text("\(asset.pixelWidth) × \(asset.pixelHeight)")
                ForEach(asset.badgeTexts, id: \.self) { badge in
                    Text(badge)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.18), in: Capsule())
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(10)
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }

    @ViewBuilder
    private var decisionHint: some View {
        if dragOffset.height < -50 && abs(dragOffset.height) > abs(dragOffset.width) {
            hintLabel("★ 超級喜歡", color: .blue)
        } else if dragOffset.width < -50 {
            hintLabel("✕ 刪除", color: .red)
        } else if dragOffset.width > 50 {
            hintLabel("♥ 保留", color: .green)
        }
    }

    private func hintLabel(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.title2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(color.opacity(0.9), in: Capsule())
            .padding(.top, 18)
    }

    private func dragGesture(for asset: PHAsset) -> some Gesture {
        DragGesture()
            .onChanged { value in
                dragOffset = value.translation
            }
            .onEnded { value in
                guard currentImageReady else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        dragOffset = .zero
                    }
                    return
                }
                let width = value.translation.width
                let height = value.translation.height
                if height < -swipeThreshold && abs(height) > abs(width) {
                    finishSwipe(asset, .superLike)
                } else if width < -swipeThreshold {
                    finishSwipe(asset, .pendingDelete)
                } else if width > swipeThreshold {
                    finishSwipe(asset, .keep)
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private func finishSwipe(_ asset: PHAsset, _ decision: Decision) {
        dragOffset = .zero
        currentImageReady = false
        store.decide(asset, decision)
    }

    private var actionButtons: some View {
        let current = store.queueAssets.first
        return VStack(spacing: 10) {
            HStack(spacing: 14) {
                Button {
                    if let current { finishSwipe(current, .pendingDelete) }
                } label: {
                    Label("刪除", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)

                Button {
                    if let current { finishSwipe(current, .superLike) }
                } label: {
                    Label("超級喜歡", systemImage: "star.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)

                Button {
                    if let current { finishSwipe(current, .keep) }
                } label: {
                    Label("保留", systemImage: "heart.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
            .controlSize(.large)
            .disabled(current == nil || !currentImageReady)

            Button {
                showFinishReview = true
            } label: {
                Label("結束整理", systemImage: "flag.checkered")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }
}
