import SwiftUI

@main
struct MediaPicsApp: App {
    @StateObject private var model: AppModel

    init() {
        let store = AssetIndexStore()
        _model = StateObject(wrappedValue: AppModel(store: store))
        BackgroundWork.register(store: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(model.appearance.colorScheme)
                .dynamicTypeSize(.xSmall ... .accessibility3)
        }
    }
}
