import Photos
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var store = PhotoStore()
    @State private var selectedTab = 0
    @State private var showFinishReview = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch store.authorizationStatus {
            case .authorized, .limited:
                mainTabs
            case .notDetermined:
                permissionRequestView
            default:
                permissionDeniedView
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshAuthorizationStatus()
            }
        }
    }

    private var mainTabs: some View {
        VStack(spacing: 0) {
            ZStack {
                SwipeView(store: store, selectedTab: $selectedTab, showFinishReview: $showFinishReview)
                    .opacity(selectedTab == 0 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 0)
                PendingDeleteView(store: store)
                    .opacity(selectedTab == 1 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 1)
                LikedView(store: store)
                    .opacity(selectedTab == 2 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 2)
                SuperLikeView(store: store)
                    .opacity(selectedTab == 3 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomBar
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            bottomBarButton(title: "整理", icon: "rectangle.stack.fill", badge: 0, isSelected: selectedTab == 0) {
                selectedTab = 0
            }
            bottomBarButton(title: "刪除", icon: "trash.fill", badge: store.pendingDeleteAssets.count, isSelected: selectedTab == 1) {
                selectedTab = 1
            }
            bottomBarButton(title: "喜歡", icon: "heart.fill", badge: store.keptAssets.count, isSelected: selectedTab == 2) {
                selectedTab = 2
            }
            bottomBarButton(title: "超級喜歡", icon: "star.fill", badge: store.superLikeAssets.count, isSelected: selectedTab == 3) {
                selectedTab = 3
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color.black)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 0.5)
        }
    }

    private func bottomBarButton(title: String, icon: String, badge: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text("\(badge)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.red, in: Capsule())
                                .offset(x: 14, y: -8)
                        }
                    }
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .regular))
            }
            .foregroundStyle(isSelected ? Color.pink : Color.gray)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var permissionRequestView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.stack")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("照片滑滑整理")
                .font(.title.bold())
            Text("右滑喜歡、左滑加入刪除、上滑超級喜歡（會另外存進「超級喜歡」相簿）。\n照片只在你的 iPhone 上處理，不會上傳到任何地方。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("允許讀取照片") {
                store.requestAccess()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("請選擇「允許取用所有照片」，才能整理整個相簿。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(32)
    }

    private var permissionDeniedView: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.photo")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("還沒有照片權限")
                .font(.title2.bold())
            Text("請到「設定 → 隱私權與安全性 → 照片」，\n把這個 App 改成「所有照片」。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("打開設定") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
    }
}
