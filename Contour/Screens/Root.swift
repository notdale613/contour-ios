import SwiftUI
import WebKit

extension Color {
    static let contour = Color(red: 0xFC / 255, green: 0x52 / 255, blue: 0)
    static let paceBlue = Color(red: 0.25, green: 0.56, blue: 1)
    static let heartRed = Color(red: 1, green: 0.27, blue: 0.29)
    static let hillTan = Color(red: 0.78, green: 0.7, blue: 0.55)
}

struct RootView: View {
    @State private var tab = Tab.home
    @StateObject private var log = Log.shared
    enum Tab: Hashable { case home, maps, record, groups, you }

    var body: some View {
        ZStack {
            // The shared page stays alive back here, because it files the workouts.
            WebSlot(home: true).ignoresSafeArea().accessibilityHidden(true)
            tabs
        }
        .environmentObject(log)
        .background(Color.black.ignoresSafeArea())
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("Home", systemImage: "house.fill") }.tag(Tab.home)
            MapsView().tabItem { Label("Maps", systemImage: "map.fill") }.tag(Tab.maps)
            RecordTab { tab = .home }.tabItem { Label("Record", systemImage: "record.circle.fill") }.tag(Tab.record)
            NavigationStack { WebPage(hash: "groups", title: "Groups", root: true) }.tabItem { Label("Groups", systemImage: "person.3.fill") }.tag(Tab.groups)
            YouView().tabItem { Label("You", systemImage: "person.crop.circle.fill") }.tag(Tab.you)
        }
        .modifier(ShrinkingBar())
    }
}

/// On iOS 26 the glass tab bar gets smaller while scrolling down.
private struct ShrinkingBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.tabBarMinimizeBehavior(.onScrollDown) } else { content }
    }
}

/// The big button at the end of a screen: glass on iOS 26, filled before.
struct MainButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.buttonStyle(.glassProminent).controlSize(.large) } else { content.buttonStyle(.borderedProminent).controlSize(.large) }
    }
}

// MARK: Pages that are still shared with the web version

/// There is one web page in the app. Whichever slot is on screen borrows it, and the home slot gets it back.
struct WebSlot: UIViewRepresentable {
    var home = false
    func makeUIView(context: Context) -> SlotView { let v = SlotView(); v.home = home; if home { SlotView.rest = v }; return v }
    func updateUIView(_ v: SlotView, context: Context) {}

    final class SlotView: UIView {
        static weak var rest: SlotView?
        var home = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            let web = WebHost.shared.view
            if window != nil { if !home || web.superview == nil { take() } } else if !home, web.superview === self { Self.rest?.take() }
        }
        func take() {
            let web = WebHost.shared.view
            web.frame = bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(web)
        }
    }
}

struct WebPage: View {
    let hash: String, title: String
    /// The page fills a tab, so there is nothing to go back to.
    var root = false
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var host = WebHost.shared
    @State private var open = false
    private let own = ["runs", "progress", "activities", "more", "maps", "you"]

    var body: some View {
        WebSlot()
            .ignoresSafeArea(edges: .bottom)
            .background(Color.black)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { host.open(hash, bare: true); open = true }
            .onDisappear { open = false }
            // The page went back to a screen that is native here.
            .onChange(of: host.at) { _, now in
                guard open else { return }
                if now != hash, own.contains(now) { if root { host.open(hash, bare: true) } else { dismiss() } } else { host.showTitle(now != hash) }
            }
    }
}

/// Changing an activity: trimming, shoes, photos, joining and deleting.
struct WebEditor: View {
    let hash: String
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var host = WebHost.shared
    @State private var open = false
    var body: some View {
        WebSlot()
            .ignoresSafeArea()
            .background(Color.black.ignoresSafeArea())
            .onAppear { host.open(hash, bare: false); open = true }
            .onDisappear { open = false }
            .onChange(of: host.at) { _, now in if open, now != hash, !now.hasPrefix("run-") { dismiss() } }
    }
}

struct RecordTab: View {
    let leave: () -> Void
    @ObservedObject private var host = WebHost.shared
    @State private var open = false
    var body: some View {
        WebSlot()
            .ignoresSafeArea()
            .background(Color.black.ignoresSafeArea())
            .onAppear { host.open("record", bare: false); open = true }
            .onDisappear { open = false }
            .onChange(of: host.at) { _, now in if open, now == "runs" { leave() } }
    }
}
