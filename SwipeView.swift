import Photos
import UIKit
import SwiftUI

struct SwipeView: View {
    @ObservedObject var store: PhotoStore
    @Binding var selectedTab: Int
    @Binding var showFinishReview: Bool

    @State private var dragOffset: CGSize = .zero
    @State private var showResetConfirm = false
    @State private var currentImageReady = false
    @State private var shareImage: UIImage?
    @State private var showShareSheet = false
    @State private var isPreparingShare = false

    private let swipeThreshold: CGFloat = 90

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                scopePicker
                menuButton
            }
            progressText
            limitedBanner
            pendingBanner
            cardArea
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .clipped()
        .onAppear {
            ImagePrefetcher.prefetch(store.queueAssets)
        }
        .onChange(of: store.queueAssets.first?.localIdentifier) { _, _ in
            ImagePrefetcher.prefetch(store.queueAssets)
        }
        .sheet(isPresented: $showFinishReview) {
            FinishReviewView(store: store)
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareImage {
                ActivityView(items: [shareImage])
            }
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

    private var menuButton: some View {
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
                .font(.system(size: 22))
                .foregroundStyle(.white)
        }
    }

    private var scopePicker: some View {
        Picker("範圍", selection: $store.scope) {
            ForEach(PhotoScope.allCases) { scope in
                Text(scope.title).tag(scope)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: .infinity)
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
                    .overlay { decisionHint }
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
        let isCurrent = asset.localIdentifier == store.queueAssets.first?.localIdentifier
        return ZStack(alignment: .bottom) {
            // Blurred copy fills the card; the sharp copy fits entirely
            // inside it, so square/landscape photos are never cropped.
            PhotoImageView(asset: asset, fill: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(1.15)
                .blur(radius: 28)
                .overlay(Color.black.opacity(0.3))
            PhotoImageView(asset: asset, onLoadStateChange: { ready in
                if asset.localIdentifier == store.queueAssets.first?.localIdentifier {
                    currentImageReady = ready
                }
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(
                colors: [.clear, .black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(asset.displayDateText)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(asset.pixelWidth) × \(asset.pixelHeight)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                    ForEach(asset.badgeTexts, id: \.self) { badge in
                        Text(badge)
                            .font(.caption.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.25), in: Capsule())
                    }
                    Spacer()
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 4, y: 1)

                if isCurrent {
                    floatingButtons(asset: asset)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
    }

    private func floatingButtons(asset: PHAsset) -> some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
            circleButton(icon: "arrow.uturn.backward", color: .yellow, size: 46) {
                store.undo()
            }
            .disabled(!store.canUndo)
            .opacity(store.canUndo ? 1 : 0.4)

            circleButton(icon: "xmark", color: .pink, size: 58) {
                finishSwipe(asset, .pendingDelete)
            }
            circleButton(icon: "star.fill", color: .blue, size: 46) {
                finishSwipe(asset, .superLike)
            }
            circleButton(icon: "heart.fill", color: .green, size: 58) {
                finishSwipe(asset, .keep)
            }
            circleButton(icon: "paperplane.fill", color: .purple, size: 46) {
                share(asset)
            }
            .overlay {
                if isPreparingShare {
                    ProgressView().tint(.white)
                }
            }
            Spacer(minLength: 0)
        }
        .disabled(!currentImageReady)
        .opacity(currentImageReady ? 1 : 0.5)
    }

    private func circleButton(icon: String, color: Color, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Color.black.opacity(0.55), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func share(_ asset: PHAsset) {
        isPreparingShare = true
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: PHImageManagerMaximumSize,
            contentMode: .aspectFit,
            options: options
        ) { result, _ in
            DispatchQueue.main.async {
                isPreparingShare = false
                if let result {
                    shareImage = result
                    showShareSheet = true
                }
            }
        }
    }

    @ViewBuilder
    private var decisionHint: some View {
        if dragOffset.height < -40 && abs(dragOffset.height) > abs(dragOffset.width) {
            stampLabel("超級喜歡", color: .blue)
                .rotationEffect(.degrees(-8))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 130)
                .opacity(min(1, abs(dragOffset.height) / 110))
        } else if dragOffset.width < -40 {
            stampLabel("刪除", color: .pink)
                .rotationEffect(.degrees(12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(24)
                .opacity(min(1, abs(dragOffset.width) / 110))
        } else if dragOffset.width > 40 {
            stampLabel("保留", color: .green)
                .rotationEffect(.degrees(-12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(24)
                .opacity(min(1, abs(dragOffset.width) / 110))
        }
    }

    private func stampLabel(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 34, weight: .heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(color, lineWidth: 4)
            )
            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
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
}


/// System share sheet for sending the current photo to other people/apps.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
