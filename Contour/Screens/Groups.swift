import MapKit
import SwiftUI

struct GroupsView: View {
    @EnvironmentObject private var log: Log
    @State private var tab = 2
    @State private var form: Form2?
    @State private var chosen: Event?
    @State private var path = NavigationPath()
    enum Form2: Identifiable { case club(Club?), event(Event?); var id: String { switch self { case .club(let c): "c" + (c?.id ?? ""); case .event(let e): "e" + (e?.id ?? "") } } }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    Section { switch tab { case 0: challenges; case 1: clubs; default: events } } header: { Tabs(names: ["Challenges", "Clubs", "Events"], pick: $tab) }
                }
                .foregroundStyle(.white).pad(.bottom, 20).id("top")
            }
            .onChange(of: tab) { reader.scrollTo("top", anchor: .top) }
            }
            .background(.black).bar("Groups").stops()
            .sheet(item: $form) { f in switch f { case .club(let c): ClubForm(was: c) { form = nil }; case .event(let e): EventForm(was: e) { form = nil } } }
            .sheet(item: $chosen) { e in EventSheet(event: e, edit: { chosen = nil; Task { try? await Task.sleep(for: .seconds(0.5)); form = .event(e) } }, dismiss: { chosen = nil }).presentationDetents([.medium]) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { NavigationLink(value: Stop.search) { BarIcon("g-search", 27.4) }.accessibilityLabel("Search") }
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.claude) { BarIcon("g-chat") }.accessibilityLabel("Claude") }
                Gap(place: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.settings) { BarIcon("g-gear") }.accessibilityLabel("Settings") }
            }
        }
    }

    // MARK: Events

    @ViewBuilder private var events: some View {
        let local = Event.coming("local", log), races = Event.coming("race", log)
        head("Local Club Events", "local").offset(y: -1.6 * U)
        if local.isEmpty { none("No local events coming up.") } else {
            ScrollView(.horizontal) { HStack(spacing: 9 * U) { ForEach(local) { e in Button { chosen = e } label: { LocalCard(event: e) }.buttonStyle(Quiet()) } }.pad(.horizontal, 16).scrollTargetLayout() }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
        }
        head("Races", "race").offset(y: 1.3 * U).pad(.top, 16)
        if races.isEmpty { none("No races coming up.") } else {
            ScrollView(.horizontal) { HStack(spacing: 12 * U) { ForEach(races) { e in Button { chosen = e } label: { RaceCard(event: e) }.buttonStyle(Quiet()) } }.pad(.horizontal, 16).scrollTargetLayout() }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
        }
        Button("Add an Event or Race") { form = .event(nil) }.buttonStyle(Pill(look: .outline, height: 44, size: 14)).padding(16 * U)
    }
    private func head(_ t: String, _ type: String) -> some View {
        HStack { Text(t).font(.u(19, .bold)); Spacer(); NavigationLink(value: Stop.progress("events-" + type)) { HStack(spacing: 3.5 * U) { Text("View all").font(.u(10.8)).foregroundStyle(Color(hex: 0xC8C8C3)); Go() }.frame(height: 44 * U).tappable() }.buttonStyle(Quiet()).foregroundStyle(Color.soft) }
            .pad(.horizontal, 16).frame(height: 63 * U)
    }
    private func none(_ t: String) -> some View { Text(t).font(.u(13)).foregroundStyle(Color.dim).pad(.horizontal, 16).pad(.vertical, 12) }

    // MARK: Challenges

    @ViewBuilder private var challenges: some View {
        let all = log.challenges, on = all.filter { !$0.done }, done = all.filter(\.done)
        if all.isEmpty { Empty(art: "e-bars", title: "No challenges yet", text: "This month’s challenges show up here once you have an activity.") }
        if !on.isEmpty { Text("This Month").font(.u(19, .bold)).pad(.horizontal, 16).frame(height: 63 * U); ForEach(on) { ChallengeCard(item: $0).pad(.horizontal, 16).pad(.bottom, 12) } }
        if !done.isEmpty { Text("Completed").font(.u(19, .bold)).pad(.horizontal, 16).frame(height: 63 * U); ForEach(done) { ChallengeCard(item: $0).pad(.horizontal, 16).pad(.bottom, 12) } }
        if !all.isEmpty { none("Counted from your own activities. They start again each month.") }
    }

    // MARK: Clubs

    @ViewBuilder private var clubs: some View {
        Band {
            HStack { Text("Create your own club").font(.u(14.6)); Spacer(); Button("Create a Club") { form = .club(nil) }.buttonStyle(Pill(look: .hot, height: 31, size: 10.8, wide: false, side: 11.5)) }.pad(.horizontal, 16).frame(height: 54 * U)
        }
        Band {
            VStack(alignment: .leading, spacing: 16.5 * U) {
                Text("Explore Local Events").font(.u(21.4, .bold))
                Text("Keep the runs and races near you here, and turn plans into \(Units.metric ? "kilometers" : "miles").").font(.u(14.6)).lineSpacing(2.5 * U)
                Button("See Your Events") { withAnimation { tab = 2 } }.buttonStyle(Pill(look: .fill, height: 34)).pad(.top, 3.5)
            }
            .pad(.horizontal, 16).pad(.top, 18).pad(.bottom, 24)
        }
        if log.settings.clubs.isEmpty { 
            Band {
                Banner()
                HStack(spacing: 14.5 * U) {
                    Icon("g-run", 30).size(48).background(Color.hot.gradient, in: RoundedRectangle(cornerRadius: 3 * U))
                    VStack(alignment: .leading, spacing: 6.5 * U) { Text("Your Running Club").font(.u(16, .bold)); HStack(spacing: 4 * U) { Icon("g-pin", 16); Text("Where you meet").font(.u(12.4)) }; Text("No clubs yet").font(.u(12.4)) }
                    Spacer(minLength: 0)
                }
                .pad(.horizontal, 16).pad(.top, 26).pad(.bottom, 18)
                Button("Add Your Club") { form = .club(nil) }.buttonStyle(Pill(look: .fill)).pad(.horizontal, 16).pad(.bottom, 18)
            }
        }
        ForEach(log.settings.clubs) { c in
            Band {
                Banner()
                ClubRow(club: c)
                HStack(spacing: 12 * U) {
                    if let u = URL(string: c.link), !c.link.isEmpty { Link("Open Page", destination: u).buttonStyle(Pill(look: .fill)) }
                    Button("Edit") { form = .club(c) }.buttonStyle(Pill())
                }
                .pad(.horizontal, 16).pad(.bottom, 18)
            }
        }
    }
}

extension Event {
    /// Public events anyone can look up, offered until the owner saves their own.
    static let known = [
        Event(id: "x-coffee-0101", type: "local", name: "Friday 5km Coffee Run", day: "2027-01-01", place: "Yitzhak Ben-Zvi Boulevard", by: "Run Club Jeru", saved: false),
        Event(id: "x-tlv-2027", type: "race", name: "Tel Aviv Bank Leumi Marathon", day: "2027-02-26", place: "Tel Aviv, Tel Aviv District", by: "5 km to marathon", saved: false)
    ]

    /// Saved and known events that are still ahead, soonest first. A weekly one shows its next date.
    @MainActor static func coming(_ type: String, _ log: Log) -> [Event] {
        let today = Day.text(.now)
        let mine = log.settings.events.map { e -> Event in
            guard e.weekly, e.day < today, !e.day.isEmpty else { return e }
            var n = e, d = e.date; while Day.text(d) < today { d = Day.add(d, 7) }; n.day = Day.text(d); return n
        }
        return (mine + known.filter { k in !log.settings.hidden.contains(k.id) && !mine.contains { $0.id == k.id } }).filter { $0.type == type && $0.day >= today }.sorted { $0.day + $0.time < $1.day + $1.time }
    }
}

struct Topo: View { var body: some View { Color(hex: 0x1C1C1A).overlay { Image(uiImage: Art.image("topo")).resizable().scaledToFill().opacity(0.5) }.clipped() } }

/// The picture on top of a club.
struct Banner: View { var body: some View { Image(uiImage: Art.image("banner")).resizable().scaledToFill().frame(height: 187 * U).wide().clipped().accessibilityHidden(true) } }

/// Where a race is, seen from the street when Apple has pictures of it, else from the air.
struct PlacePicture: View {
    let place: String
    @State private var picture: UIImage?
    var body: some View {
        Topo().overlay { if let picture { Image(uiImage: picture).resizable().scaledToFill().saturation(0.85).contrast(1.2).overlay { Color.black.opacity(0.36) }.transition(.opacity) } }.clipped().accessibilityHidden(true)
            .task(id: place) { let p = await Self.find(place); withAnimation { picture = p } }
    }

    private static var kept: [String: UIImage] = [:]
    private static func file(_ place: String) -> URL? {
        let name = Data(place.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_").prefix(120)
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("place-\(name).jpg")
    }
    static func find(_ place: String) async -> UIImage? {
        guard !place.isEmpty else { return nil }
        if let p = kept[place] { return p }
        if let f = file(place), let d = try? Data(contentsOf: f), let p = UIImage(data: d) { kept[place] = p; return p }
        guard let c = try? await CLGeocoder().geocodeAddressString(place).first?.location?.coordinate else { return nil }
        let size = CGSize(width: 343 * U, height: 210 * U)
        var p: UIImage?
        for (a, b) in [(0.0, 0.0), (0.004, 0.0), (0.0, -0.004), (-0.004, 0.004)] where p == nil {
            guard let s = try? await MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: c.latitude + a, longitude: c.longitude + b)).scene else { continue }
            let o = MKLookAroundSnapshotter.Options(); o.size = size
            p = try? await MKLookAroundSnapshotter(scene: s, options: o).snapshot.image
        }
        if p == nil {
            let o = MKMapSnapshotter.Options(); o.size = size; o.mapType = .satelliteFlyover
            o.camera = MKMapCamera(lookingAtCenter: c, fromDistance: 900, pitch: 58, heading: 20)
            p = try? await MKMapSnapshotter(options: o).start().image
        }
        if let p { kept[place] = p; if let f = file(place) { try? p.jpegData(compressionQuality: 0.85)?.write(to: f) } }
        return p
    }
}

struct ClubRow: View {
    let club: Club
    var body: some View {
        HStack(spacing: 14.5 * U) {
            Text(club.name.prefix(1).uppercased()).font(.u(24, .bold)).size(48).background(Color.hot.gradient, in: RoundedRectangle(cornerRadius: 3 * U))
            VStack(alignment: .leading, spacing: 4 * U) { Text(club.name).font(.u(16, .bold)); if !club.place.isEmpty { HStack(spacing: 4 * U) { Icon("g-pin", 16); Text(club.place).font(.u(12.4)) } } }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white).padding(16 * U)
    }
}

private struct Calendar1: View {
    let day: String
    var body: some View {
        let d = Day.date(day)
        VStack(spacing: 0) {
            Text(d.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.u(10.8, .bold)).foregroundStyle(.white).wide(.center).frame(height: 18 * U).background(Color.hot)
            Text("\(Calendar.current.component(.day, from: d))").font(.u(26)).foregroundStyle(.black).frame(height: 28 * U)
            Text(d.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.u(9)).foregroundStyle(Color(hex: 0x6D6B66)).frame(height: 15 * U)
        }
        .size(52, 61).background(.white).clipShape(RoundedRectangle(cornerRadius: 3 * U))
    }
}

func ahead(_ day: String) -> String {
    let n = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Day.date(day)).day ?? 0
    return n == 0 ? "Today" : n == 1 ? "Tomorrow" : n > 0 ? "In \(n) days" : "Over"
}

struct LocalCard: View {
    let event: Event
    var body: some View {
        HStack(spacing: 16 * U) {
            Calendar1(day: event.day).offset(y: -1.8 * U)
            VStack(alignment: .leading, spacing: 11 * U) {
                Text(event.name).font(.u(16, .bold)).lineLimit(1)
                HStack(spacing: 4 * U) { Icon("g-run", 16); Text((["Running", event.place].filter { !$0.isEmpty }).joined(separator: " · ")).font(.u(12.4)).lineLimit(1) }
                Text([event.by, event.weekly ? "Every week" : ahead(event.day)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.u(12.4)).lineLimit(1)
            }
            .wide()
        }
        .foregroundStyle(.white).pad(.horizontal, 16).size(318, 106).background(Color.raised, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous))
    }
}

struct RaceCard: View {
    let event: Event
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlacePicture(place: event.place).size(343, 210).overlay(alignment: .topTrailing) { Text(Day.nice(event.day)).font(.u(11, .bold)).pad(.horizontal, 8).frame(height: 23 * U).background(Color(hex: 0x3A3A38), in: RoundedRectangle(cornerRadius: 3 * U)).padding(12 * U) }
            VStack(alignment: .leading, spacing: 6.2 * U) {
                Text(event.name).font(.u(14.6, .bold)).lineLimit(1).pad(.bottom, 1)
                if !event.place.isEmpty { row("g-pin", event.place) }
                if !event.by.isEmpty { row("g-run", event.by) } else if event.dist > 0 { row("g-run", Units.far(event.dist)) }
                row("g-timer", ahead(event.day))
            }
            .pad(.horizontal, 16).pad(.top, 12.5).pad(.bottom, 13)
        }
        .foregroundStyle(.white).frame(width: 343 * U, alignment: .leading).background(Color.raised).clipShape(RoundedRectangle(cornerRadius: 14 * U, style: .continuous))
    }
    private func row(_ i: String, _ t: String) -> some View { HStack(spacing: 4 * U) { Icon(i, 16); Text(t).font(.u(12.6)).lineLimit(1) } }
}

struct ChallengeCard: View {
    let item: Challenge
    var body: some View {
        HStack(spacing: 7.5 * U) {
            Icon(item.art, 75)
            VStack(alignment: .leading, spacing: 9.5 * U) {
                Text(item.title).font(.u(14.6, .bold)).lineLimit(1)
                HStack(spacing: 6 * U) { Icon("g-rings", 17); Text(Units.count(item.have, item.unit) + " / " + Units.count(item.want, item.unit)); Spacer(); Text(item.done ? "Done" : item.left < 1 ? "Ends today" : item.left == 1 ? "1 day left" : "\(item.left) days left") }.font(.u(12.2)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.8)
                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0x3A3A38)); Capsule().fill(item.done ? Color.good : Color.hot).frame(width: max(4, g.size.width * CGFloat(min(1.0, item.have / item.want)))) } }.frame(height: 4 * U).pad(.top, 2)
            }
        }
        .foregroundStyle(.white).pad(.leading, 8.5).pad(.trailing, 14).frame(height: 95 * U).background(Color.raised, in: RoundedRectangle(cornerRadius: 12 * U, style: .continuous)).accessibilityElement(children: .combine)
    }
}

// MARK: Sheets

struct EventSheet: View {
    let event: Event, edit: () -> Void
    @State private var hiding = false
    @State private var asking = false
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var failed = false
    private var raw: [String: Any] {
        var o: [String: Any] = ["id": event.id, "type": event.type, "name": event.name, "day": event.day]
        for (k, v) in [("place", event.place), ("by", event.by), ("link", event.link), ("time", event.time)] where !v.isEmpty { o[k] = v }
        if event.dist > 0 { o["rd"] = event.dist }; if event.weekly { o["wk"] = 1 }
        return o
    }
    var body: some View {
        NavigationStack {
            List {
                Section { LabeledContent("Date", value: Day.date(event.day).formatted(date: .complete, time: .omitted) + (event.time.isEmpty ? "" : ", " + event.time)); if event.dist > 0 { LabeledContent("Distance", value: Units.far(event.dist)) }; if !event.place.isEmpty { LabeledContent("Place", value: event.place) }; if !event.by.isEmpty { LabeledContent("About", value: event.by) } }
                Section {
                    if !event.saved { Button("Save to My Events") { done { await EventForm.store(raw, log) } }; Button("Don’t Show This", role: .destructive) { hiding = true } }
                    if event.type == "race", log.settings.race != event.day, event.day >= Day.text(.now) {
                        Menu("Make It My Race Goal") { ForEach([(5000.0, "5K"), (10000, "10K"), (21097.5, "Half Marathon"), (42195, "Marathon")], id: \.0) { m, n in Button(n) { done { await goal(m) } } } }
                    }
                    if let u = URL(string: event.link), !event.link.isEmpty { Link("Open Its Page", destination: u) }
                    if event.saved { Button("Edit", action: edit); Button(goalToo ? "Remove, With Its Race Goal" : "Remove", role: .destructive) { asking = true }.confirmationDialog("Remove this event?", isPresented: $asking, titleVisibility: .visible) { Button("Yes, Remove It", role: .destructive) { done { await remove() } } } }
                }
            }
            .navigationTitle(event.name).navigationBarTitleDisplayMode(.inline)
            .alert("Hide this event? It does not come back.", isPresented: $hiding) { Button("Hide It", role: .destructive) { done { await log.configure(["hidden": log.settings.hidden + [event.id]]) } } }
            .alert("Could not save. Try again.", isPresented: $failed) {}
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
    /// Another distance turns the goal time into the matching one.
    private func goal(_ m: Double) async -> Bool {
        guard await EventForm.store(raw.merging(["rd": m]) { $1 }, log) else { return false }
        return await log.configure(["race": event.day, "rd": m == 42195 ? 0 : m, "goal": EventForm.turned(log, m)])
    }
    private var goalToo: Bool { log.settings.race == event.day && event.type == "race" }
    private func remove() async -> Bool {
        var c: [String: Any] = [:]
        // one of the suggested events would come straight back as a suggestion
        if Event.known.contains(where: { $0.id == event.id }) { c["hidden"] = log.settings.hidden.filter { $0 != event.id } + [event.id] }
        if goalToo { c["race"] = "" }
        return await log.rewrite("events", c) { $0.filter { $0["id"] as? String != event.id } }
    }
    private func done(_ f: @escaping @MainActor () async -> Bool) { Task { if await f() { dismiss() } else { failed = true } } }
}

/// The saved list as it is stored, so fields these screens don't know stay as they are.
@MainActor
func stored(_ key: String) async -> [[String: Any]] {
    ((try? await DocStore.shared.get("config/main")).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any])?[key] as? [[String: Any]] ?? []
}
private func web(_ s: String) -> String? {
    let t = s.trimmingCharacters(in: .whitespaces); if t.isEmpty { return "" }
    guard let u = URL(string: t.lowercased().hasPrefix("http") ? t : "https://" + t), let h = u.host(), h.contains("."), ["http", "https"].contains(u.scheme?.lowercased()) else { return nil }
    return u.absoluteString
}

struct EventForm: View {
    let was: Event?
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var past = false
    @State private var e = Event()
    @State private var first = Event()
    @State private var firstDay = Date.now
    @State private var leaving = false
    @State private var day = Date.now
    @State private var problem = ""
    @State private var busy = false
    /// The goal time for another distance: the same effort, or what recent runs point to.
    static func turned(_ log: Log, _ m: Double) -> Double {
        let s = log.settings
        if s.goal > 0, abs(m - s.raceDist) < 1 { return s.goal }
        let g = s.goal > 0 ? s.goal * pow(m / s.raceDist, 1.06) : log.predict(m) ?? 0
        return (g / 30).rounded() * 30
    }
    static func store(_ o: [String: Any], _ log: Log) async -> Bool { await log.rewrite("events") { $0.filter { $0["id"] as? String != o["id"] as? String } + [o] } }
    var body: some View {
        NavigationStack {
            Form {
                Picker("Kind", selection: $e.type) { Text("Race").tag("race"); Text("Local event").tag("local") }.pickerStyle(.segmented)
                TextField("Name", text: $e.name); DatePicker("Date", selection: $day, displayedComponents: .date)
                if e.type == "race" { Picker("Distance", selection: $e.dist) { Text("Not sure yet").tag(0.0); Text("5K").tag(5000.0); Text("10K").tag(10000.0); Text("Half marathon").tag(21097.5); Text("Marathon").tag(42195.0) } } else { Toggle("Every week", isOn: $e.weekly) }
                TextField("Place, optional", text: $e.place); TextField("Organizer, optional", text: $e.by); TextField("Link, optional", text: $e.link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
            }
            .navigationTitle(was == nil ? "Add Event" : "Edit Event").navigationBarTitleDisplayMode(.inline).interactiveDismissDisabled()
            .once { if let was { e = was; day = was.date } else { e.id = "g\(Int(Date.now.timeIntervalSince1970 * 1000))" }; first = e; firstDay = day }
            .alert("Saved under past events", isPresented: $past) { Button("OK") { dismiss() } } message: { Text("This day has already been. You find it under View all, at the bottom.") }
            .alert("Discard your changes?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Editing", role: .cancel) {} }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if e != first || day != firstDay { leaving = true } else { dismiss() } } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(busy) } }
        }
    }
    private func save() {
        guard !e.name.trimmingCharacters(in: .whitespaces).isEmpty else { problem = "Give it a name first."; return }
        guard let link = web(e.link) else { problem = "That link does not look right."; return }
        busy = true
        Task {
            defer { busy = false }
            var o = await stored("events").first { $0["id"] as? String == e.id } ?? [:]
            for (k, v) in ["id": e.id, "type": e.type, "name": e.name, "day": Day.text(day)] { o[k] = v }
            o["place"] = e.place.isEmpty ? nil : e.place; o["link"] = link.isEmpty ? nil : link; o["rd"] = e.type == "race" && e.dist > 0 ? e.dist : nil; o["wk"] = e.type == "local" && e.weekly ? 1 : nil
            o["by"] = e.by.isEmpty ? nil : e.by
            guard await Self.store(o, log) else { problem = "Could not save. Try again."; return }
            if let was, was.type == "race", was.day == log.settings.race {
                var goal: [String: Any] = was.day != Day.text(day) ? ["race": Day.text(day)] : [:]
                if e.dist > 0, e.dist != was.dist { goal["rd"] = e.dist == 42195 ? 0 : e.dist; goal["goal"] = Self.turned(log, e.dist) }
                // no longer a race, so there is nothing to count down to
                if e.type != "race" { goal = ["race": ""] }
                if !goal.isEmpty, !(await log.configure(goal)) { problem = "The event is saved, but your race goal could not be changed. Try again."; return }
            }
            if Day.text(day) < Day.text(.now), !(e.type == "local" && e.weekly), was?.day != Day.text(day) { past = true } else { dismiss() }
        }
    }
}

struct ClubForm: View {
    @State private var leaving = false
    @State private var asking = false
    let was: Club?
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var name = ""
    @State private var place = ""
    @State private var link = ""
    @State private var problem = ""
    @State private var busy = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name); TextField("Where they meet, optional", text: $place); TextField("Link, optional", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
                if let was { Button("Remove Club", role: .destructive) { asking = true }.confirmationDialog("Remove this club?", isPresented: $asking, titleVisibility: .visible) { Button("Remove It", role: .destructive) { put { $0.filter { $0["id"] as? String != was.id } } } } }
            }
            .navigationTitle(was == nil ? "Create a Club" : "Edit Club").navigationBarTitleDisplayMode(.inline).interactiveDismissDisabled()
            .once { if let was { name = was.name; place = was.place; link = was.link } }
            .alert("Discard your changes?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Editing", role: .cancel) {} }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if name != was?.name ?? "" || place != was?.place ?? "" || link != was?.link ?? "" { leaving = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { problem = "Give it a name first."; return }
                        guard let l = web(link) else { problem = "That link does not look right."; return }
                        var o: [String: Any] = ["id": was?.id ?? "g\(Int(Date.now.timeIntervalSince1970 * 1000))", "name": name.trimmingCharacters(in: .whitespaces)]
                        if !place.isEmpty { o["place"] = place }; if !l.isEmpty { o["link"] = l }
                        let new = o
                        put { list in was == nil ? list + [new] : list.map { $0["id"] as? String == was?.id ? new : $0 } }
                    }
                    .disabled(busy)
                }
            }
        }
    }
    private func put(_ f: @escaping ([[String: Any]]) -> [[String: Any]]) {
        busy = true
        Task { defer { busy = false }; if await log.rewrite("clubs", [:], f) { dismiss() } else { problem = "Could not save. Try again." } }
    }
}
