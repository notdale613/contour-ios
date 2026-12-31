import SwiftUI

@main
struct ContourApp: App {
    @Environment(\.scenePhase) private var phase
    @StateObject private var host = WebHost()

    var body: some Scene {
        WindowGroup {
            WebScreen(host: host)
                .ignoresSafeArea()
                .background(Color.black.ignoresSafeArea())
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, now in
            if now == .active { host.wake() }
        }
    }
}
