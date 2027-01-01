import SwiftUI

@main
struct ContourApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.hot)
                .preferredColorScheme(.dark)
                .dynamicTypeSize(.large)
        }
        .backgroundTask(.appRefresh(LiveLink.later)) { await LiveLink.shared.sendRecent() }
        .onChange(of: phase) { _, now in
            if now == .active { Log.shared.newDay(); WebHost.shared.wake(); LiveLink.shared.check(); LiveLink.shared.kick() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Task { await DocStore.shared.onChange { path in Task { @MainActor in LiveLink.shared.changed(path); Log.shared.changed() } } }
        #if DEBUG
        if Demo.on { Demo.guardFreezes(); Demo.busy(); return true }
        #endif
        HealthSync.shared.watch {
            if UIApplication.shared.applicationState == .active { WebHost.shared.wake() } else { await LiveLink.shared.sendRecent() }
        }
        return true
    }
}
