import Photos
import UIKit
import SwiftUI

struct SwipeView: View {
    @ObservedObject var store: PhotoStore
    @Binding var selectedTab: Int
    @Binding var showFinishReview: Bool

    @State private var dragOffset: CGSize = .zero
    @State private var currentImageReady = false
    @State private var shareImage: UIImage?
    @State private var showShareSheet = false
    @State private var isPreparingShare = false
    @State private var customOrderMode: QueueOrderMode?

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
        .sheet(item: $customOrderMode) { mode in
            CustomStartPickerView(store: store, mode: mode)
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareImage {
                ActivityView(items: [shareImage])
            }
        }
    }

    private var menuButton: some View {
        Menu {
            Button {
                store.setOrderMode(.oldestToNewest)
            } label: {
                Label(
                    "從舊到新",
                    systemImage: store.orderMode == .oldestToNewest ? "checkmark" : "arrow.down"
                )
            }
            Button {
                store.setOrderMode(.newestToOldest)
            } label: {
                Label(
                    "從新到舊",
                    systemImage: store.orderMode == .newestToOldest ? "checkmark" : "arrow.up"
                )
            }
            Divider()
            Button {
                customOrderMode = .customOlder
            } label: {
                Label(
                    "自訂進度往前",
                    systemImage: store.orderMode == .customOlder ? "checkmark" : "backward.end"
                )
            }
            Button {
                customOrderMode = .customNewer
            } label: {
                Label(
                    "自訂進度往後",
                    systemImage: store.orderMode == .customNewer ? "checkmark" : "forward.end"
                )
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
            Text("已整理 \(reviewed) / \(total) 張 · 喜歡 \(store.keptCount) · 待刪除 \(store.pendingDeleteAssets.count) · 超級喜歡 \(store.superLikeAssets.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(store.orderDescription)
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
                Text(emptyQueueTitle)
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

    private var emptyQueueTitle: String {
        if store.scopedAssets.isEmpty { return "這個範圍沒有照片" }
        switch store.orderMode {
        case .customOlder:
            return "從自訂照片往前都整理完了"
        case .customNewer:
            return "從自訂照片往後都整理完了"
        case .oldestToNewest, .newestToOldest:
            return "這個範圍都整理完了"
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
            stampLabel("喜歡", color: .green)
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


extension QueueOrderMode: Identifiable {
    var id: String { rawValue }
}

/// Lets Tai choose the exact photo a custom queue starts from.
/// "往前" then continues toward older photos; "往後" toward newer photos.
struct CustomStartPickerView: View {
    @ObservedObject var store: PhotoStore
    let mode: QueueOrderMode
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIdentifier: String?
    @State private var jumpDate = Date()
    @State private var jumpTargetIdentifier: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)

    private var assets: [PHAsset] {
        store.scopedAssets
    }

    private var selectedAsset: PHAsset? {
        guard let selectedIdentifier else { return nil }
        return assets.first { $0.localIdentifier == selectedIdentifier }
    }

    private var directionText: String {
        mode == .customOlder ? "往前（往舊的照片）" : "往後（往新的照片）"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("選一張照片當起點，之後會從這張開始\(directionText)整理。已經標記過的照片不會重複出現，會自動從下一個未整理的照片開始。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 10) {
                    DatePicker("跳到日期", selection: $jumpDate, displayedComponents: .date)
                        .labelsHidden()
                    Button("跳到這天") {
                        jumpToDate()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(assets, id: \.localIdentifier) { asset in
                                pickerCell(asset)
                                    .id(asset.localIdentifier)
                            }
                        }
                    }
                    .onAppear {
                        prepareInitialSelection()
                        if let selectedIdentifier {
                            DispatchQueue.main.async {
                                proxy.scrollTo(selectedIdentifier, anchor: .center)
                            }
                        }
                    }
                    .background(Color.black.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        if assets.isEmpty {
                            Text("這個範圍沒有照片")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: jumpTargetIdentifier) { _, target in
                        guard let target else { return }
                        withAnimation {
                            proxy.scrollTo(target, anchor: .top)
                        }
                    }
                }
            }
            .padding()
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let selectedAsset {
                Text("起點：\(selectedAsset.displayDateText)\(decisionSuffix(for: selectedAsset))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("請先點選一張照片")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button {
                guard let selectedAsset else { return }
                store.setCustomOrder(mode: mode, anchor: selectedAsset)
                dismiss()
            } label: {
                Text("從這張開始\(mode == .customOlder ? "往前" : "往後")")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(selectedAsset == nil)
        }
        .padding()
        .background(.bar)
    }

    private func pickerCell(_ asset: PHAsset) -> some View {
        let isSelected = asset.localIdentifier == selectedIdentifier
        return Button {
            selectedIdentifier = asset.localIdentifier
            if let creationDate = asset.creationDate {
                jumpDate = creationDate
            }
        } label: {
            PhotoImageView(
                asset: asset,
                targetSize: CGSize(width: 240, height: 240),
                fill: true,
                allowsNetwork: false
            )
            .aspectRatio(1, contentMode: .fill)
            .clipped()
            .overlay(alignment: .topLeading) {
                if let decision = store.decisions[asset.localIdentifier] {
                    Image(systemName: decisionIcon(decision))
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(decisionColor(decision), in: Circle())
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.pink)
                        .background(Circle().fill(Color.white))
                        .padding(4)
                }
            }
            .overlay {
                if isSelected {
                    Rectangle().stroke(Color.pink, lineWidth: 3)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func decisionIcon(_ decision: Decision) -> String {
        switch decision {
        case .keep: return "heart.fill"
        case .pendingDelete: return "trash.fill"
        case .superLike: return "star.fill"
        }
    }

    private func decisionColor(_ decision: Decision) -> Color {
        switch decision {
        case .keep: return .green
        case .pendingDelete: return .red
        case .superLike: return .blue
        }
    }

    private func decisionSuffix(for asset: PHAsset) -> String {
        guard let decision = store.decisions[asset.localIdentifier] else { return "" }
        switch decision {
        case .keep: return "（已標記喜歡）"
        case .pendingDelete: return "（已標記刪除）"
        case .superLike: return "（已標記超級喜歡）"
        }
    }

    private func prepareInitialSelection() {
        guard selectedIdentifier == nil else { return }
        if store.orderMode == mode,
           let anchor = store.customAnchorIdentifier,
           assets.contains(where: { $0.localIdentifier == anchor }) {
            selectedIdentifier = anchor
        } else if let current = store.queueAssets.first,
                  assets.contains(where: { $0.localIdentifier == current.localIdentifier }) {
            selectedIdentifier = current.localIdentifier
        } else {
            selectedIdentifier = mode == .customOlder ? assets.last?.localIdentifier : assets.first?.localIdentifier
        }
        if let date = selectedAsset?.creationDate {
            jumpDate = date
        }
    }

    private func jumpToDate() {
        let start = Calendar.current.startOfDay(for: jumpDate)
        let target = assets.first { ($0.creationDate ?? .distantPast) >= start } ?? assets.last
        guard let target else { return }
        selectedIdentifier = target.localIdentifier
        // Clear first so tapping 跳到這天 again for the same photo still scrolls.
        jumpTargetIdentifier = nil
        DispatchQueue.main.async {
            jumpTargetIdentifier = target.localIdentifier
        }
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
