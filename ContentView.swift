import Photos
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var store = PhotoStore()
    @State private var selectedTab = 0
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
        TabView(selection: $selectedTab) {
            SwipeView(store: store, selectedTab: $selectedTab)
                .tabItem { Label("整理", systemImage: "rectangle.stack") }
                .tag(0)

            PendingDeleteView(store: store)
                .tabItem { Label("待刪除", systemImage: "trash") }
                .badge(store.pendingDeleteAssets.count)
                .tag(1)

            SuperLikeView(store: store)
                .tabItem { Label("超級喜歡", systemImage: "star.fill") }
                .badge(store.superLikeAssets.count)
                .tag(2)
        }
    }

    private var permissionRequestView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.stack")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("照片滑滑整理")
                .font(.title.bold())
            Text("右滑保留、左滑加入待刪除、上滑超級喜歡（會另外存進「超級喜歡」相簿）。\n照片只在你的 iPhone 上處理，不會上傳到任何地方。")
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
