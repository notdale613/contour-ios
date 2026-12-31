import SwiftUI

@main
struct ContourApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.contour)
                .preferredColorScheme(.dark)
                .dynamicTypeSize(.large)
        }
        .onChange(of: phase) { _, now in
            if now == .active { WebHost.shared.wake(); LiveLink.shared.kick() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Task { await DocStore.shared.onChange { path in Task { @MainActor in LiveLink.shared.changed(path); Log.shared.changed() } } }
        HealthSync.shared.watch {
            if UIApplication.shared.applicationState == .active { WebHost.shared.wake() } else { await LiveLink.shared.sendRecent() }
        }
        return true
    }
}
