// TrackerApp.swift — app entry point. The composition root (AppDependencies)
// is built exactly once and handed to the shell model; scenario boot and
// deep links are resolved inside AppDependencies/AppModel.

import SwiftUI

@main
struct TrackerApp: App {
    @State private var model = AppModel(deps: AppDependencies())

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}
