import ImageIO
import SwiftUI

/// Places the home bar can go.
enum Stop: Hashable { case run(String), search, notices, claude, settings, progress(String), post(Post) }

extension View {
    func stops() -> some View {
        navigationDestination(for: Stop.self) { s in
                switch s {
                case .run(let id): ActivityView(id: id)
                case .search: SearchView()
                case .notices: NoticesView()
                case .claude: ClaudeView()
                case .settings: SettingsView()
                case .progress(let what): DetailView(what: what)
                case .post(let p): TalkView(id: p.id, title: "Comments")
                }
            }
    }
}

struct HomeView: View {
    @EnvironmentObject private var log: Log
    @ObservedObject private var host = WebHost.shared
    @AppStorage("feedOrder") private var order = "new"
    @State private var shown = 15
    @State private var path = NavigationPath()
    @State private var opened = false
    @State private var note = ""
    @State private var moved = false
    @State private var making: Making?
    enum Making: String, Identifiable { case post, photos, manual; var id: String { rawValue } }

    /// Dark rounds under the glass buttons of the bar, so they stay dark on every picture that scrolls under them.
    private var shade: some View {
        GeometryReader { g in
            let w = g.size.width, top = g.safeAreaInsets.top, e = Edge26.room(w) + 22
            ForEach([e, e + 56, w - e - 56, w - e], id: \.self) { x in Circle().fill(.black.opacity(0.6)).frame(width: 43, height: 43).position(x: x, y: -top + Self.clock + 22) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private static var clock: CGFloat { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 50 }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    let list = feed
                    if !log.loaded { ProgressView().tint(.white).padding(60 * U); if log.stuck > 2 { Text("Your log cannot be read right now. Contour keeps trying. If this stays, restart the iPhone. Nothing is deleted.").font(.u(13)).foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.horizontal, 32 * U) } } else if log.runs.isEmpty { empty } else { Streak() }
                    ForEach(list.prefix(shown)) { i in
                        Group { switch i { case .run(let r): FeedCard(run: r, stamp: log.stamp); case .post(let p): PostCard(post: p) } }
                            .onAppear { if i.id == list.prefix(shown).last?.id, shown < list.count { shown += 15 } }
                    }
                }
                .pad(.bottom, 20).background { if #unavailable(iOS 18.0) { ScrollPlace.reader } }
            }
            .coordinateSpace(name: "page")
            .overlay(alignment: .top) { if #available(iOS 26.0, *) { shade } }
            // the bar is grey while the page is at its top, and the page shows through it while it scrolls
            .background { VStack(spacing: 0) { Color.page.frame(height: 120); Color.black }.ignoresSafeArea() }
            .overlay(alignment: .top) { if !moved { Rectangle().fill(Color(hex: 0x1F1F1F)).frame(height: 0.8).allowsHitTesting(false) } }
            .scrolled { y in let on = y > 2; if on != moved { moved = on } }
            .bar("", solid: false)
            .stops()
            .refreshable {
                host.lookNow(); try? await Task.sleep(for: .seconds(1))
                for _ in 0..<12 where host.healthStatus.hasPrefix("Looking") { try? await Task.sleep(for: .seconds(0.5)) }
                withAnimation { note = host.healthStatus }
            }
            .overlay(alignment: .top) { if !note.isEmpty { Text(note).font(.u(12.6)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 16 * U).padding(.vertical, 10 * U).background(Color.raised, in: RoundedRectangle(cornerRadius: 18 * U)).padding(12 * U).transition(.opacity) } }
            .task(id: note) { if !note.isEmpty { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled { withAnimation { note = "" } } } }
            .fullScreenCover(item: $making) { m in
                switch m { case .post: PostView { making = nil }; case .photos: PostView(pickFirst: true) { making = nil }; case .manual: AddView { making = nil } }
            }
            #if DEBUG
            .onAppear { let a = ProcessInfo.processInfo.arguments; if Demo.on, path.isEmpty, !opened, let i = a.firstIndex(of: "-open"), i + 1 < a.count { opened = true; path.append(Stop.run(a[i + 1])) } }
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { making = .post } label: { Label { Text("Post") } icon: { Image(uiImage: Art.tab("g-post", 24)) } }
                        Button { making = .photos } label: { Label { Text("Photos") } icon: { Image(uiImage: Art.tab("g-photo", 24)) } }
                        Button { making = .manual } label: { Label { Text("Manual Activity") } icon: { Image(uiImage: Art.tab("g-manual", 24)) } }
                    } label: { BarIcon("g-plus", 30) }.accessibilityLabel("Add")
                }
                Gap(place: .topBarLeading)
                ToolbarItem(placement: .topBarLeading) { NavigationLink(value: Stop.search) { BarIcon("g-search", 27.4) }.accessibilityLabel("Search") }
                ToolbarItem(placement: .principal) { NavigationLink(value: Stop.progress("race")) { RacePill() }.buttonStyle(.plain) }
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.claude) { BarIcon("g-chat") }.accessibilityLabel("Claude") }
                Gap(place: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.notices) { BarIcon("g-bell") }.accessibilityLabel("Notifications") }
            }
        }
    }

    enum Item: Identifiable {
        case run(Run), post(Post)
        var id: String { switch self { case .run(let r): r.id; case .post(let p): "post-" + p.id } }
        var at: String { switch self { case .run(let r): r.day + r.time; case .post(let p): p.day + p.time } }
    }
    private var feed: [Item] {
        let all = log.runs.map(Item.run) + log.posts.map(Item.post)
        switch order {
        case "old": return all.sorted { $0.at < $1.at }
        case "long": return all.sorted { a, b in func s(_ i: Item) -> Double { if case .run(let r) = i { r.sec } else { 0 } }; return s(a) > s(b) }
        default: return log.posts.isEmpty ? all : all.sorted { $0.at > $1.at }
        }
    }

    private var empty: some View {
        Band {
            Empty(art: "e-watch", title: "No activities yet", text: host.healthStatus.isEmpty ? "Workouts from Apple Health appear here by themselves." : host.healthStatus)
            Button("Check Apple Health") { host.lookNow() }.buttonStyle(Pill(look: .fill, height: 44, size: 14.6)).padding(16 * U)
        }
    }
}

/// The black pill in the middle of the bar: days until the race, or this week so far.
private struct RacePill: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        HStack(spacing: 6 * U) {
            Icon("g-flag-on", 16)
            Text(log.raceDays.map { $0 == 0 ? "Race day" : $0 == 1 ? "1 day" : "\($0) days" } ?? Units.far(log.sum(Day.monday(.now)).dist)).font(.u(12.6, .bold)).foregroundStyle(.white)
        }
        .frame(width: 97 * U, height: 36 * U).background(.black, in: Capsule()).overlay { Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1) }
    }
}

// MARK: The streak card and its pages

private struct Streak: View {
    @EnvironmentObject private var log: Log
    @State private var page: Int? = 0
    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    week.containerRelativeFrame(.horizontal).id(0)
                    totals("Your weekly snapshot", Day.monday(.now), .distantFuture).containerRelativeFrame(.horizontal).id(1)
                    totals("This month", Calendar.current.dateInterval(of: .month, for: .now)!.start, .distantFuture).containerRelativeFrame(.horizontal).id(2)
                    totals("This year", Calendar.current.dateInterval(of: .year, for: .now)!.start, .distantFuture).containerRelativeFrame(.horizontal).id(3)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging).scrollPosition(id: $page).scrollIndicators(.hidden).frame(height: 142 * U)
            HStack(spacing: 7.6 * U) { ForEach(0..<4, id: \.self) { i in Circle().fill(i == (page ?? 0) ? .white : Color(hex: 0x3D3D3D)).size(5.7) } }
                .frame(height: 20 * U).offset(y: -3 * U).accessibilityHidden(true)
        }
        .background(Color.page).pad(.bottom, 3)
    }

    private var week: some View {
        let monday = Day.monday(.now), today = Day.text(.now)
        return ZStack(alignment: .topLeading) {
            HStack {
                Text("Your streak").font(.u(12.4, .bold)); Spacer()
                ShareLink(item: "\(log.streak) week streak in Contour") {
                    HStack(spacing: 4 * U) { Icon("g-share", 16); Text("Share").font(.u(10.9, .bold)) }
                        .frame(width: 73 * U, height: 31 * U).overlay { Capsule().strokeBorder(.white.opacity(0.42), lineWidth: 0.9) }.contentShape(Capsule())
                }
            }
            .pad(.leading, 26).pad(.trailing, 24).pad(.top, 9)
            NavigationLink(value: Stop.progress("streak")) {
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        Tinted("g-flame", 41, .hot).size(43, 45).overlay { Text("\(log.streak)").font(.u(14.6, .bold)).foregroundStyle(Color(hex: 0x150A05)).offset(y: 7.5 * U) }
                        Text(log.streak == 1 ? "Week" : "Weeks").font(.u(11, .semibold)).foregroundStyle(Color.hot).frame(height: 14 * U).pad(.top, 2)
                    }
                    .frame(width: 60 * U).offset(x: 26 * U, y: 62.5 * U)
                    ForEach(0..<7, id: \.self) { i in
                        let d = Day.add(monday, i), t = Day.text(d), done = log.runs.filter { $0.day == t }
                        VStack(spacing: 13.5 * U) {
                            Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(.u(11.6)).foregroundStyle(Color(hex: 0xC4C4BF)).frame(height: 15 * U)
                            if let r = done.last {
                                Circle().fill(.white).size(26).overlay { Icon(Art.kind(r.kind), 18).colorInvert() }
                                    .overlay(alignment: .topTrailing) { if done.count > 1 { Circle().fill(.white).size(8).background { Circle().fill(Color.page).size(11) }.offset(x: 4 * U, y: 0) } }
                            } else {
                                Text("\(Calendar.current.component(.day, from: d))").font(.u(11.6)).foregroundStyle(t == today ? .white : Color.faint).size(26)
                            }
                        }
                        .frame(width: 38.7 * U).offset(x: (92.2 + 38.7 * CGFloat(i)) * U, y: 67 * U)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tappable()
            }
            .buttonStyle(.plain).accessibilityLabel("\(log.streak) week streak").zIndex(-1)
        }
        .foregroundStyle(.white)
    }

    private func totals(_ title: String, _ a: Date, _ b: Date) -> some View {
        let s = log.sum(a, b)
        return VStack(alignment: .leading, spacing: 0) {
            HStack { Text(title).font(.u(16.8, .bold)); Spacer(); NavigationLink("See more", value: Stop.progress("weeks")).font(.u(12.6, .semibold)).foregroundStyle(Color.hot) }.frame(height: 44 * U)
            HStack(spacing: 24.6 * U) { Num(name: "Runs", value: "\(s.n)"); Num(name: "Time", value: Units.hours(s.sec)); Num(name: "Distance", value: Units.distance(s.dist)) }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white).pad(.horizontal, 16).pad(.top, 8)
    }
}

// MARK: Feed

/// Face, name and when, at the top of every card.
struct Who: View {
    let line: String, icon: String?
    var place = ""
    @EnvironmentObject private var log: Log
    var body: some View {
        HStack(alignment: .top, spacing: 12 * U) {
            Face(size: 48)
            VStack(alignment: .leading, spacing: 1 * U) {
                Text(log.shownName).font(.u(12.7, .bold)).frame(height: 19 * U)
                HStack(spacing: 3 * U) { if let icon, place.isEmpty { Icon(icon, 18) }; Text(line).font(.u(11)).lineLimit(2) }.frame(minHeight: 18 * U)
                if !place.isEmpty { HStack(spacing: 3 * U) { if let icon { Icon(icon, 18) }; Text(place).font(.u(11)).lineLimit(1) }.frame(height: 18 * U) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
    }
}

/// Like, note and share.
struct Social: View {
    let run: Run
    private var summary: String { ([run.name, Day.when(run.day, run.time)] + mainStats(run).map { "\($0.0): \($0.1)" }).joined(separator: "\n") }
    @EnvironmentObject private var log: Log
    @State private var talking = false
    @State private var failed = false
    var body: some View {
        HStack(spacing: 0) {
            Button { Task { if !(await log.edit(run.id, ["fav": run.fav ? NSNull() as Any : 1 as Any])) { failed = true } } } label: { Icon(run.fav ? "g-like-on" : "g-like-off", 25).offset(y: -1.5 * U).wide(.center).frame(height: 44 * U).tappable() }
                .sensoryFeedback(.selection, trigger: run.fav).accessibilityLabel(run.fav ? "Unlike" : "Like")
            Button { talking = true } label: {
                Icon("g-note", 25).overlay(alignment: .topTrailing) { if let n = log.talk[run.id]?.count, n > 0 { Text("\(n)").font(.u(9, .bold)).padding(3 * U).background(Color.hot, in: Circle()).offset(x: 7 * U, y: -5 * U) } }
                    .wide(.center).frame(height: 44 * U).tappable()
            }
            .accessibilityLabel("Comments")
            ShareLink(item: summary) { Icon("g-share", 25).wide(.center).frame(height: 44 * U).tappable() }.accessibilityLabel("Share")
        }
        .buttonStyle(Quiet()).foregroundStyle(.white)
        .alert("Could not save. Try again.", isPresented: $failed) {}
        .sheet(isPresented: $talking) { NavigationStack { TalkView(id: run.id, title: "Comments", sheet: true) }.presentationDetents([.medium, .large]) }
    }
}

struct Private: View {
    var size: CGFloat = 18
    @ObservedObject private var live = LiveLink.shared
    private var place: String { live.connected ? "It is kept on this iPhone and in your own Claude mailbox." : "It stays on this iPhone and is never posted anywhere." }
    var body: some View {
        HStack(alignment: .center, spacing: 12 * U) {
            Icon("g-lock", size).frame(width: 16 * U)
            Text("Only you can view this activity. " + place).font(.u(10.8)).lineSpacing(1.2 * U).foregroundStyle(Color(hex: 0xBDBDB8)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FeedCard: View {
    let run: Run
    /// Only there to draw the card again on a new day or in other units.
    let stamp: String
    @AppStorage("showBody") private var showBody = true
    @AppStorage("highlight") private var highlight = "map"
    @ObservedObject private var places = Places.shared
    /// The line is there before the name of the place is known, so nothing below it moves later.
    private var spot: String { let n = places.name(run); return n.isEmpty && !run.line.isEmpty ? run.word : n }
    var body: some View {
        Band {
            NavigationLink(value: Stop.run(run.id)) {
                VStack(alignment: .leading, spacing: 0) {
                    Who(line: Day.when(run.day, run.time, short: true) + (run.from.isEmpty ? "" : " · " + run.from), icon: Art.kind(run.kind), place: spot).pad(.top, 24)
                    Text(run.name).font(.u(19.6, .bold)).multilineTextAlignment(.leading).pad(.top, 25)
                    HStack(spacing: 24.6 * U) { ForEach(mainStats(run), id: \.0) { Num(name: $0.0, value: $0.1) } }.pad(.top, 19)
                    if !run.notes.isEmpty { Text(run.notes).font(.u(13)).foregroundStyle(Color.soft).lineLimit(3).multilineTextAlignment(.leading).pad(.top, 10) }
                    if highlight == "photo" { Shots(ids: run.photos); art } else { art; Shots(ids: run.photos) }
                    Private().pad(.top, 13)
                }
                .foregroundStyle(.white).pad(.horizontal, 16).tappable()
            }
            .buttonStyle(.plain).onAppear { places.want(run) }
            Social(run: run).pad(.horizontal, run.line.isEmpty ? 0 : 7).pad(.top, 14).pad(.bottom, 14)
        }
    }
    @ViewBuilder private var art: some View {
        if !run.line.isEmpty { RoutePicture(run: run).pad(.horizontal, -16).pad(.top, 23.5) }
        else if run.kind == "strength", showBody, !run.muscles.isEmpty {
            Figure(muscles: run.muscles).size(174.8, 238).wide(.center).pad(.vertical, 6).background(LinearGradient(colors: [Color(hex: 0x0F0F0F), Color(hex: 0x262626)], startPoint: .top, endPoint: .bottom)).pad(.horizontal, -16).pad(.top, 18)
        }
    }
}

/// Pictures of an activity or a post, side by side.
struct Shots: View {
    let ids: [String]
    /// Whether a tap shows the photo in full. In the feed it opens the activity instead.
    var opens = false
    @State private var looking: Look?
    private struct Look: Identifiable { let id: String }
    var body: some View {
        if !ids.isEmpty {
            ScrollView(.horizontal) { HStack(spacing: 6 * U) { ForEach(ids, id: \.self) { one($0) } } }
                .scrollIndicators(.hidden).pad(.top, 14)
                .fullScreenCover(item: $looking) { PhotoPages(ids: ids, at: $0.id) }
        }
    }
    @ViewBuilder private func one(_ id: String) -> some View {
        let s = Shot(id: id).size(ids.count == 1 ? 343 : 230, 230).clipShape(RoundedRectangle(cornerRadius: 10 * U, style: .continuous))
        if opens { Button { looking = Look(id: id) } label: { s }.buttonStyle(Quiet()).accessibilityLabel("Open photo") } else { s }
    }
}

/// Photos over the whole screen, one after the other.
struct PhotoPages: View {
    let ids: [String]
    @State var at: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        TabView(selection: $at) { ForEach(ids, id: \.self) { Shot(id: $0, whole: true).tag($0) } }
            .tabViewStyle(.page(indexDisplayMode: ids.count > 1 ? .always : .never)).background(.black)
            .overlay(alignment: .topTrailing) { Button { dismiss() } label: { Image(systemName: "xmark").font(.u(16, .semibold)).foregroundStyle(.white).size(44).background(Color.raised, in: Circle()) }.accessibilityLabel("Close").padding(16 * U) }
    }
}

struct Shot: View {
    let id: String
    var whole = false
    /// In the gallery: a smaller copy than in the feed. Only a photo over the whole screen is read in full, and every copy is given back when it scrolls away.
    var small = false
    @State private var image: UIImage?
    private static let thumbs: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 150; c.totalCostLimit = 60_000_000; return c }()
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 30; c.totalCostLimit = 80_000_000; return c }()
    private var side: Int { small ? 480 : 900 }
    var body: some View {
        (whole ? Color.black : Color.raised).overlay { if let image = image ?? (whole ? nil : Self.thumbs.object(forKey: "\(id) \(side)" as NSString)) { Image(uiImage: image).resizable().aspectRatio(contentMode: whole ? .fit : .fill) } }.clipped()
            .task(id: id) { if let i = whole ? await Self.load(id) : await Self.thumb(id, side), !Task.isCancelled { image = i } }
            .onDisappear { image = nil }
            .accessibilityLabel("Photo")
    }
    static func load(_ id: String) async -> UIImage? {
        if let have = cache.object(forKey: id as NSString) { return have }
        guard let t = try? await DocStore.shared.get("photos/" + id), let made = await Task.detached(operation: { read(t) }).value else { return nil }
        cache.setObject(made, forKey: id as NSString, cost: Int(made.size.width * made.size.height * made.scale * made.scale) * 4); return made
    }
    private static func thumb(_ id: String, _ side: Int) async -> UIImage? {
        let key = "\(id) \(side)" as NSString
        if let have = thumbs.object(forKey: key) { return have }
        guard let t = try? await DocStore.shared.get("photos/" + id), let made = await Task.detached(operation: { () -> UIImage? in
            guard let d = bytes(t), let s = CGImageSourceCreateWithData(d as CFData, nil),
                  let c = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary) else { return nil }
            return UIImage(cgImage: c)
        }).value else { return nil }
        thumbs.setObject(made, forKey: key, cost: Int(made.size.width * made.size.height) * 4); return made
    }
    private nonisolated static func bytes(_ t: String) -> Data? {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any], let s = o["d"] as? String, let c = s.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(s[s.index(after: c)...]))
    }
    private nonisolated static func read(_ t: String) -> UIImage? { bytes(t).flatMap { UIImage(data: $0) }?.preparingForDisplay() }
}

private struct PostCard: View {
    let post: Post
    @EnvironmentObject private var log: Log
    @State private var asking = false
    @State private var failed = false
    var body: some View {
        Band {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Who(line: Day.when(post.day, post.time), icon: nil)
                    Menu { Button("Delete", systemImage: "trash", role: .destructive) { asking = true } } label: { Icon("g-dots", 24).size(44) }.accessibilityLabel("Post options").offset(x: 10 * U, y: -10 * U)
                }
                .pad(.top, 24)
                if !post.text.isEmpty { Text(post.text).font(.u(14.6)).pad(.top, 16) }
                Shots(ids: post.photos, opens: true)
                HStack(spacing: 0) {
                    if post.talk { NavigationLink(value: Stop.post(post)) { Icon("g-note", 25).overlay(alignment: .topTrailing) { if let n = log.talk[post.id]?.count, n > 0 { Text("\(n)").font(.u(9, .bold)).padding(3 * U).background(Color.hot, in: Circle()).offset(x: 7 * U, y: -5 * U) } }.wide(.center).frame(height: 44 * U).tappable() }.accessibilityLabel("Comments on the post") }
                    Button { Task { var a: [Any] = post.text.isEmpty ? [] : [post.text]; for p in post.photos { if let i = await Shot.load(p) { a.append(i) } }; WebHost.shared.hand(a) } } label: { Icon("g-share", 25).wide(.center).frame(height: 44 * U).tappable() }.accessibilityLabel("Share")
                }
                .buttonStyle(Quiet()).pad(.vertical, 14)
            }
            .foregroundStyle(.white).pad(.horizontal, 16)
        }
        .alert("Delete this post?", isPresented: $asking) {
            Button("Delete", role: .destructive) { Task {
                // The post goes first: if that fails, its photos and comments are still there.
                guard await WebHost.shared.remove("posts/" + post.id) else { failed = true; return }
                for p in post.photos { _ = await WebHost.shared.remove("photos/" + p) }
                _ = await WebHost.shared.remove("talk/" + post.id)
            } }
        }
        .alert("Could not delete. Try again.", isPresented: $failed) {}
    }
}

// MARK: Comments: the owner's own remarks under an activity or a post

struct TalkView: View {
    let id: String, title: String
    var sheet = false
    @State private var leaving = false
    private var begun: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    @EnvironmentObject private var log: Log
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var failed = false
    var body: some View {
        let list = log.talk[id] ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 18 * U) {
                if list.isEmpty { Empty(art: "e-find", title: "No comments yet", text: "Write down how it went. Only you can see this, and Claude if you connected it.") }
                ForEach(list) { r in
                    HStack(alignment: .top, spacing: 12 * U) {
                        Face(size: 36)
                        VStack(alignment: .leading, spacing: 3 * U) { Text(log.shownName).font(.u(12.7, .bold)); Text(r.text).font(.u(14.6)); Text(r.at.formatted(date: .abbreviated, time: .shortened)).font(.u(11)).foregroundStyle(Color.dim) }
                        Spacer(minLength: 0)
                        Menu { Button("Delete", systemImage: "trash", role: .destructive) { Task { if !(await log.unremark(id, r)) { failed = true } } } } label: { Icon("g-dots", 20).size(40) }.accessibilityLabel("Comment options")
                    }
                }
            }
            .wide().padding(16 * U)
        }
        .background(Color.page).foregroundStyle(.white).bar(title)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10 * U) {
                TextField("Add a comment", text: $text, axis: .vertical).lineLimit(1...4).font(.system(size: 16)).padding(.horizontal, 16 * U).padding(.vertical, 11 * U).background(Color.field, in: RoundedRectangle(cornerRadius: 22 * U))
                Button("Send") { let t = text.trimmingCharacters(in: .whitespacesAndNewlines); text = ""; Task { if !(await log.remark(id, t)) { if text.isEmpty { text = t }; failed = true } } }
                    .font(.u(14.6, .semibold)).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12 * U).background(Color.page)
        }
        .alert("Could not save. Try again.", isPresented: $failed) {}
        .alert("Discard your comment?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Writing", role: .cancel) {} }
        .interactiveDismissDisabled(begun).navigationBarBackButtonHidden(!sheet && begun)
        .toolbar { if !sheet && begun { ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.backward") { leaving = true }.foregroundStyle(.white) } } }
        .toolbar { if sheet { ToolbarItem(placement: .cancellationAction) { Button("Close") { if begun { leaving = true } else { dismiss() } } } } }
    }
}
