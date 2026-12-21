import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Theme.softBackground.ignoresSafeArea()
            TabView(selection: $model.selectedTab) {
                AlbumsView()
                    .tabItem { Label("Albums", systemImage: "photo.stack.fill") }
                    .tag(RootTab.albums)
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                    .tag(RootTab.settings)
            }
            .tint(Theme.accent)
        }
        .task { await model.bootstrap() }
        .sheet(isPresented: $model.showScan) {
            ScanProgressView()
                .environmentObject(model)
        }
        .alert("Media Pics", isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button("OK", role: .cancel) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}
