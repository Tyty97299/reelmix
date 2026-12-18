import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Theme.softBackground.ignoresSafeArea()
            TabView(selection: $model.selectedTab) {
                HomeView()
                    .tabItem { Label("Library", systemImage: "photo.on.rectangle.angled") }
                    .tag(RootTab.library)
                TemplatesView()
                    .tabItem { Label("Templates", systemImage: "rectangle.stack.fill") }
                    .tag(RootTab.templates)
                SavedReelsView()
                    .tabItem { Label("Reels", systemImage: "film.stack.fill") }
                    .tag(RootTab.reels)
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                    .tag(RootTab.settings)
            }
            .tint(Theme.accent)
            .sheet(isPresented: $model.showMake) {
                MakeView(initialPrompt: model.makePrefill)
                    .environmentObject(model)
            }
        }
        .task { await model.bootstrap() }
        .onChange(of: model.showMake) { _, isShowing in
            if !isShowing { model.presentPendingEditorIfNeeded() }
        }
        .sheet(isPresented: $model.showScan) {
            ScanProgressView()
                .environmentObject(model)
        }
        .fullScreenCover(item: $model.editorSession) { session in
            EditorView(session: session)
                .environmentObject(model)
        }
    }
}
