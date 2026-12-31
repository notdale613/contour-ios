import SwiftUI
import UniformTypeIdentifiers

/// One line in Settings: a name, sometimes a second line, and what it is set to or where it goes.
struct SetRow<End: View>: View {
    let title: String
    var text = ""
    @ViewBuilder let end: End
    var body: some View {
        HStack(spacing: 12 * U) {
            VStack(alignment: .leading, spacing: 5 * U) { Text(title).font(.u(14.6)); if !text.isEmpty { Text(text).font(.u(12.6)).foregroundStyle(Color.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) } }
            Spacer(minLength: 0); end
        }
        .foregroundStyle(.white).pad(.horizontal, 16).pad(.vertical, text.isEmpty ? 0 : 12).frame(minHeight: 48 * U).tappable()
    }
}
extension SetRow where End == Go { init(_ t: String, _ x: String = "") { title = t; text = x; end = Go() } }

/// A line with an icon and two texts.
struct IconRow: View {
    let icon: String, title: String, text: String
    var size: CGFloat = 32, mark: Mark = .go, big = false
    enum Mark { case go, tick, none }
    private var plain: CGFloat { icon == "g-dev" ? 36 : big ? 31 : 33 }
    var body: some View {
        HStack(alignment: big ? .top : .center, spacing: big ? 5 * U : size == 32 ? 17.8 * U : 14 * U) {
            Group { if icon == "g-heart-on" { Tinted(icon, 31, .white) } else { Icon(icon, size == 32 ? plain : size) } }.size(38)
                .pad(.leading, big ? 5 : 0).offset(y: big ? -1 * U : 0)
            VStack(alignment: .leading, spacing: (big ? 5.7 : 2.7) * U) { Text(title).font(.u(14.6)); Text(text).font(.u(11.7)).lineSpacing(1.5 * U).foregroundStyle(Color.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                .frame(maxWidth: big ? 216 * U : nil, alignment: .leading)
            Spacer(minLength: 0)
            Group {
                switch mark {
                case .go: Go()
                case .tick: Tick().stroke(Color.hot, style: StrokeStyle(lineWidth: 2.2 * U)).size(19, 13).pad(.trailing, 10)
                case .none: EmptyView()
                }
            }
            .frame(maxHeight: big ? .infinity : nil)
        }
        .foregroundStyle(.white).pad(.horizontal, 16).pad(.vertical, 16).frame(minHeight: 72 * U).fixedSize(horizontal: false, vertical: true).tappable()
    }
}
private struct Tick: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.34, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); return p }
}

struct SettingsView: View {
    @EnvironmentObject private var log: Log
    @ObservedObject private var host = WebHost.shared
    @AppStorage("temp") private var temp = ""
    @AppStorage("highlight") private var highlight = "map"
    @AppStorage("showBody") private var showBody = true
    @AppStorage("picture") private var picture = "standard"
    @AppStorage("feedOrder") private var order = "new"
    @State private var naming = false
    @State private var looked = false
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Strip("Training", height: 60, down: -3.4)
                NavigationLink { RaceView() } label: { race }.background(.black)
                NavigationLink { RaceView() } label: { IconRow(icon: raceArt, title: "Your Race Goal", text: log.settings.race.isEmpty ? "Choose a race and a goal time" : log.raceName + ", " + Day.nice(log.settings.race), size: 36) }
                NavigationLink { PlanView() } label: { IconRow(icon: "e-route", title: "Training Plans", text: "See and change your running plan, from 5K to marathon", size: 36) }
                Strip("Account " + log.settings.name)
                NavigationLink { DevicesView() } label: { IconRow(icon: "g-dev", title: "Connect an app or device", text: "Your watch’s workouts come in through Apple Health", mark: .none) }
                NavigationLink { ClaudeView() } label: { IconRow(icon: "g-blocks", title: "AI Assistants", text: "Connect Claude for personalized conversations on your activities and training", mark: .none) }
                NavigationLink { DevicesView() } label: { SetRow("Manage apps and devices") }
                Button { host.lookNow(); looked = true } label: { SetRow(title: "Check Apple Health Now", text: looked ? host.healthStatus : "") { EmptyView() } }
                Button { naming = true } label: { SetRow("Change Name") }
                NavigationLink { BodyView() } label: { SetRow("Body Measurements", "Used to work out your effort and calories") }
                NavigationLink { HelpView() } label: { SetRow("Help") }
                Strip("Apple Health")
                NavigationLink { HealthView() } label: { IconRow(icon: "e-heart", title: "Health", text: "Your sleep, resting heart rate and fitness over time", size: 36) }
                Strip("Preferences")
                preferences
                NavigationLink { BackupView() } label: { Text("Back Up My Data") }.buttonStyle(Pill(look: .hot, height: 47, size: 14.6)).pad(.horizontal, 16).pad(.vertical, 14)
            }
            .buttonStyle(Quiet())
        }
        .background(Color.page).bar("Settings", solid: false)
        .sheet(isPresented: $naming) { NameSheet().presentationDetents([.medium]) }
        .alert("Could not save. Try again.", isPresented: $failed) {}
    }

    private var race: some View {
        HStack(spacing: 11 * U) {
            ZStack {
                // a moulded coin: a raised rim, and the middle pressed in
                Seal().fill(LinearGradient(colors: [Color(hex: 0xFF6A3A), Color(hex: 0xC92E08)], startPoint: .topLeading, endPoint: .bottomTrailing).shadow(.inner(color: .black.opacity(0.35), radius: 1.5 * U, x: -U, y: -1.5 * U)))
                Seal().fill(LinearGradient(colors: [Color(hex: 0xE8481A), Color(hex: 0xC22A06)], startPoint: .topLeading, endPoint: .bottomTrailing).shadow(.inner(color: Color(hex: 0x5E1200).opacity(0.75), radius: 6 * U, x: -2 * U, y: -3 * U)).shadow(.inner(color: Color(hex: 0x7A1A02).opacity(0.7), radius: 1.5 * U, x: U, y: 1.5 * U))).padding(4.5 * U)
                // the light on the lacquer
                Seal().fill(RadialGradient(colors: [Color(hex: 0xFFC2A0).opacity(0.55), .clear], center: UnitPoint(x: 0.27, y: 0.2), startRadius: 0, endRadius: 40 * U)).padding(5 * U)
                Seal().stroke(LinearGradient(colors: [Color(hex: 0xFFB08C).opacity(0.75), .clear, Color(hex: 0xFF7A48).opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1 * U).padding(1.2 * U)
                VStack(spacing: -3 * U) { if let d = log.raceDays { Text("RACE IN").font(.u(9, .bold)); Text("\(d)").font(.u(d > 99 ? 30 : 36, .heavy)); Text(d == 1 ? "DAY" : "DAYS").font(.u(9, .bold)) } else { Icon("g-flag-on", 34).colorMultiply(.white) } }
            }
            .shadow(color: .black.opacity(0.35), radius: 1, y: 1).size(117)
            VStack(alignment: .leading, spacing: 7 * U) {
                Text(log.raceDays == nil ? "Pick your next race" : "Get ready for your \(log.raceName)").font(.u(15.6, .bold)).lineSpacing(2.5 * U).multilineTextAlignment(.leading)
                Text(raceText).font(.u(12.6)).lineSpacing(2 * U).foregroundStyle(Color.soft).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white).pad(.horizontal, 3).frame(height: 134 * U).background(Color.raised, in: RoundedRectangle(cornerRadius: 12 * U, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 12 * U, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 0.8) }
        .pad(.horizontal, 16).pad(.bottom, 14)
    }
    private var raceArt: String { ["5K": "e-r5k", "10K": "e-r10k", "Half Marathon": "e-rhalf"][log.raceName] ?? "e-rfull" }
    private var raceText: String {
        guard log.raceDays != nil else { return "Set a date and a goal time, and count down to it here." }
        let s = log.settings; let now = log.predict(s.raceDist).map { " You are on track for \(Units.clock($0))." } ?? ""
        return (s.goal > 0 ? "Your goal is \(Units.clock(s.goal))." : "Set a goal time to aim for.") + now
    }

    @ViewBuilder private var preferences: some View {
        SetRow(title: "Appearance") { value("Dark") }
        NavigationLink { PrivacyView() } label: { SetRow("Privacy Controls") }
        choice("Units of Measurement", "", log.settings.metric ? "km" : "mi", [("mi", "Imperial"), ("km", "Metric")]) { v in Task { if !(await log.configure(["unit": v])) { failed = true } } }
        choice("Temperature", "", temp.isEmpty ? (log.settings.metric ? "c" : "f") : temp, [("f", "Fahrenheit"), ("c", "Celsius")]) { temp = $0 }
        choice("Default Highlight Image", "Highlight the map or a photo to represent your activities in the feed.", highlight, [("map", "Map"), ("photo", "Photo")]) { highlight = $0 }
        Toggle(isOn: $showBody) { Text("Show Muscle Map").font(.u(14.6)).foregroundStyle(.white) }.tint(.hot).pad(.trailing, 2).pad(.horizontal, 16).frame(height: 48 * U)
        choice("Default Maps", "", picture, [("standard", "Standard"), ("satellite", "Satellite")]) { picture = $0 }
        choice("Feed Ordering", "Change how activities are ordered in your feed", order, [("new", "Latest"), ("old", "Oldest"), ("long", "Longest")]) { order = $0 }
        NavigationLink { ZonesView() } label: { SetRow("Training Zones", "Customize your training zones") }
        NavigationLink { ShoesView() } label: { SetRow("Gear") }
        NavigationLink { GoalsView() } label: { SetRow("Weekly Goals") }
        NavigationLink { StatsView() } label: { SetRow("Statistics") }
        NavigationLink { DetailView(what: "trophies") } label: { SetRow("Trophies") }
        NavigationLink { HealthView() } label: { SetRow("Health Data") }
        NavigationLink { NoticesView() } label: { SetRow("Notifications") }
        NavigationLink { ClaudeView() } label: { SetRow("Claude Live Link") }
        NavigationLink { BackupView() } label: { SetRow("Restore a Backup") }
    }
    private func value(_ t: String) -> some View { Text(t).font(.u(12.6)).foregroundStyle(Color(hex: 0x929292)) }
    private func choice(_ title: String, _ text: String, _ now: String, _ all: [(String, String)], _ set: @escaping (String) -> Void) -> some View {
        Menu { Picker(title, selection: Binding(get: { now }, set: set)) { ForEach(all, id: \.0) { Text($0.1).tag($0.0) } } } label: { SetRow(title: title, text: text) { value(all.first { $0.0 == now }?.1 ?? "") } }
    }
}

/// The wavy edge of the race badge.
private struct Seal: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY), n = 180, w = min(r.width, r.height) / 2
        for i in 0...n {
            let a: Double = Double(i) / Double(n) * 2.0 * Double.pi
            let d: Double = Double(w) * (0.975 + 0.025 * cos(a * 24.0))
            let q = CGPoint(x: c.x + CGFloat(d * cos(a)), y: c.y + CGFloat(d * sin(a)))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath(); return p
    }
}

struct DevicesView: View {
    @EnvironmentObject private var log: Log
    @ObservedObject private var host = WebHost.shared
    @ObservedObject private var live = LiveLink.shared
    @State private var looked = false
    var body: some View {
        let recent = Day.text(Day.add(.now, -90)), names = Set(log.runs.filter { $0.day > recent && !$0.from.isEmpty && $0.from != "Typed in" }.map(\.from)).sorted()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Strip("Manage devices")
                Group {
                    Link(destination: URL(string: "https://support.apple.com/108779")!) { IconRow(icon: "g-dev", title: "Connect a new device", text: "Let your watch’s own app save its workouts to Apple Health. Contour picks them up from there.", big: true) }
                    ForEach(names, id: \.self) { IconRow(icon: "g-dev", title: $0, text: "Workouts come in by themselves", mark: .tick, big: true) }
                    Strip("Tools")
                    NavigationLink { ClaudeView() } label: { IconRow(icon: "g-blocks", title: "AI Assistants", text: live.connected ? "Claude can read your training" : "Connect Claude for personalized conversations on your activities and training", mark: live.connected ? .tick : .go, big: true) }
                    Strip("Services")
                    Button { host.lookNow(); looked = true } label: { IconRow(icon: "g-heart-on", title: "Health", text: looked && !host.healthStatus.isEmpty ? host.healthStatus : names.isEmpty ? "Tap to look for workouts in Apple Health" : "Connected with Apple Health. Tap to look for new workouts.", mark: names.isEmpty ? .go : .tick, big: true) }
                    Strip("Backup")
                    NavigationLink { BackupView() } label: { IconRow(icon: "g-save", title: "Back up my data", text: "Keep a copy of everything in Files or iCloud", big: true) }
                }
                .background(Color.page)
            }
            .buttonStyle(Quiet())
        }
        .background(.black).navigationTitle("").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Forms

private struct SaveBar: ViewModifier {
    let title: String, save: @MainActor () async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var problem = ""
    @State private var busy = false
    func body(content: Content) -> some View {
        content.navigationTitle(title).navigationBarTitleDisplayMode(.inline).scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save") { busy = true; Task { if let p = await save() { problem = p } else { dismiss() }; busy = false } }.disabled(busy) } }
            .alert(problem, isPresented: Binding(get: { !problem.isEmpty }, set: { if !$0 { problem = "" } })) {}
    }
}
private let notSaved = "Could not save. Try again."
private func number(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
private func plain(_ v: Double, _ digits: Int = 1) -> String { v > 0 ? v.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never)) : "" }

struct Field: View {
    let name: String
    @Binding var text: String
    var hint = "Not set", unit = ""
    var body: some View { LabeledContent(name) { HStack(spacing: 5) { TextField(hint, text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing); if !unit.isEmpty { Text(unit).foregroundStyle(.secondary) } } } }
}

struct GoalsView: View {
    @EnvironmentObject private var log: Log
    @State private var runs = ""
    @State private var dist = ""
    var body: some View {
        let w = log.week(Day.monday(.now)).filter { $0.kind == "run" }
        Form {
            Section { Field(name: "Runs", text: $runs, unit: "a week"); Field(name: "Distance", text: $dist, unit: Units.short + " a week") } header: { Text("Weekly goal") } footer: { Text("Leave a field empty to remove it. When both are filled in, the ring counts runs.") }
            Section("This week so far") { LabeledContent("Runs", value: "\(w.count)"); LabeledContent("Distance", value: Units.distance(w.reduce(0) { $0 + $1.dist }, 1)) }
        }
        .onAppear { runs = log.settings.weekRuns > 0 ? "\(log.settings.weekRuns)" : ""; dist = plain(log.settings.week / Units.length) }
        .modifier(SaveBar(title: "Weekly Goals") {
            let n = runs.isEmpty ? 0 : number(runs) ?? -1, d = dist.isEmpty ? 0 : number(dist) ?? -1
            guard (0...50).contains(n), n.rounded() == n, (0...500).contains(d) else { return "Check the numbers." }
            return await log.configure(["weekN": n > 0 ? Int(n) as Any : NSNull() as Any, "week": d > 0 ? (d * Units.length) as Any : NSNull() as Any]) ? nil : notSaved
        })
    }
}

struct RaceView: View {
    @EnvironmentObject private var log: Log
    @State private var on = false
    @State private var day = Day.add(.now, 84)
    @State private var dist = 42195.0
    @State private var h = 0
    @State private var m = 0
    @State private var s = 0
    var body: some View {
        Form {
            Section { Toggle("I have a race", isOn: $on).tint(.hot); if on { DatePicker("Race day", selection: $day, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date); Picker("Distance", selection: $dist) { Text("5K").tag(5000.0); Text("10K").tag(10000.0); Text("Half marathon").tag(21097.5); Text("Marathon").tag(42195.0) } } }
            if on {
                Section("Goal time") {
                    HStack(spacing: 0) { wheel("h", 12, $h); wheel("min", 60, $m); wheel("s", 60, $s) }.frame(height: 130)
                    if let p = log.predict(dist) { LabeledContent("Likely time today", value: Units.clock(p)) }
                }
            }
        }
        .onAppear {
            let c = log.settings, g = Int(c.goal); on = log.raceDays != nil; if on { day = Day.date(c.race) }
            dist = [5000, 10000, 21097.5, 42195].min { abs($0 - c.raceDist) < abs($1 - c.raceDist) } ?? 42195; h = min(11, g / 3600); m = g / 60 % 60; s = g % 60
        }
        .modifier(SaveBar(title: "Race Goal") {
            let g = h * 3600 + m * 60 + s
            if on, g > 0, dist / Double(g) > 6.6 { return "That goal is faster than the world record." }
            return await log.configure(on ? ["race": Day.text(day), "rd": dist == 42195 ? 0 : dist, "goal": g] : ["race": ""]) ? nil : notSaved
        })
    }
    private func wheel(_ u: String, _ n: Int, _ v: Binding<Int>) -> some View { Picker(u, selection: v) { ForEach(0..<n, id: \.self) { Text("\($0) \(u)").tag($0) } }.pickerStyle(.wheel) }
}

struct BodyView: View {
    @EnvironmentObject private var log: Log
    @State private var top = ""
    @State private var rest = ""
    @State private var weight = ""
    var body: some View {
        Form {
            Section { Field(name: "Highest heart rate", text: $top, unit: "bpm"); Field(name: "Resting heart rate", text: $rest, unit: "bpm") } footer: { Text("Used for Relative Effort.") }
            Section { Field(name: "Weight", text: $weight, unit: log.settings.metric ? "kg" : "lb") } footer: { Text("Used for the calories of activities that came without them.") }
        }
        .onAppear { top = plain(log.settings.max, 0); rest = plain(log.settings.rest, 0); weight = plain(log.settings.kilos * (log.settings.metric ? 1 : 2.20462)) }
        .modifier(SaveBar(title: "Body Measurements") {
            guard let a = number(top), let b = number(rest), (120...230).contains(a), (25...110).contains(b), b < a - 30 else { return "Check the heart rates." }
            let k = weight.isEmpty ? 0 : (number(weight) ?? -1) / (log.settings.metric ? 1 : 2.20462)
            guard k == 0 || (25...300).contains(k) else { return "Check the weight." }
            return await log.configure(["max": Int(a), "rest": Int(b), "kg": k > 0 ? (k * 10).rounded() / 10 as Any : NSNull() as Any]) ? nil : notSaved
        })
    }
}

struct ZonesView: View {
    @EnvironmentObject private var log: Log
    @State private var z = ["", "", "", ""]
    var body: some View {
        Form {
            Section { ForEach(0..<4, id: \.self) { i in Field(name: "Zone \(i + 2) starts at", text: $z[i], unit: "bpm") } } header: { Text("Heart rate zones") } footer: { Text("Zone 1 is everything below the first number.") }
            Button("Work Them Out From My Highest Heart Rate") { let m = log.settings.max; z = [0.6, 0.7, 0.8, 0.9].map { "\(Int((m * $0).rounded()))" } }
        }
        .onAppear { z = log.settings.zones.map { plain($0, 0) } }
        .modifier(SaveBar(title: "Training Zones") {
            let v = z.compactMap(number)
            guard v.count == 4, zip(v, v.dropFirst()).allSatisfy({ $0 < $1 }), v[0] >= 60, v[3] <= 230 else { return "Each zone has to start higher than the one before it." }
            return await log.configure(["z": v.map { Int($0) }]) ? nil : notSaved
        })
    }
}

extension Log {
    func worn(_ s: Shoe) -> Double { runs.reduce(s.start) { $1.shoe == s.id ? $0 + $1.dist : $0 } }
}

struct ShoesView: View {
    @EnvironmentObject private var log: Log
    @State private var adding = false
    @State private var renaming: Shoe?
    @State private var dropping: Shoe?
    @State private var unsaved = false
    @State private var name = ""
    @State private var start = ""
    @State private var failed = false
    var body: some View {
        let all = log.settings.shoes
        List {
            if all.isEmpty { Empty(art: "e-shoe", title: "No shoes yet", text: "Add the pair you run in, and see how far it has carried you.").listRowBackground(Color.clear) }
            ForEach(all) { s in
                Menu {
                    if s.id == log.settings.shoe { Button("Stop Using This Pair") { save(["shoe": ""]) } } else if !s.gone { Button("Use for New Runs") { save(["shoe": s.id]) } }
                    Button(s.gone ? "Bring Back" : "Retire") { change(s.id, s.gone ? 0 : 1) }
                    Button("Rename") { name = s.name; renaming = s }
                    Button("Delete", role: .destructive) { dropping = s }
                } label: {
                    HStack(spacing: 14) {
                        Icon("g-walk", 26); VStack(alignment: .leading, spacing: 3) { Text(s.name).font(.headline); Text(s.id == log.settings.shoe ? "Used for new runs" : s.gone ? "Retired" : "In the closet").font(.footnote).foregroundStyle(.secondary) }
                        Spacer(); Text(Units.distance(log.worn(s), 0)).monospacedDigit()
                    }
                    .foregroundStyle(.white).opacity(s.gone ? 0.5 : 1)
                }
            }
        }
        .navigationTitle("Gear").navigationBarTitleDisplayMode(.inline)
        .alert(notSaved, isPresented: $failed) {}
        .alert("Rename Shoes", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { s in
            TextField("Name of the pair", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { rewrite { $0.map { $0["id"] as? String == s.id ? $0.merging(["name": n]) { $1 } : $0 } } } }
        }
        .confirmationDialog("Delete these shoes?", isPresented: Binding(get: { dropping != nil }, set: { if !$0 { dropping = nil } }), titleVisibility: .visible, presenting: dropping) { s in
            Button("Delete", role: .destructive) { rewrite(s.id == log.settings.shoe ? ["shoe": ""] : [:]) { $0.filter { $0["id"] as? String != s.id } } }
        } message: { _ in Text("Your activities stay. To keep the distance, retire the pair instead.") }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") { name = ""; start = ""; adding = true } } }
        .sheet(isPresented: $adding) {
            NavigationStack {
                Form { TextField("Name of the pair", text: $name); Field(name: "Already worn", text: $start, hint: "0", unit: Units.short) }
                    .navigationTitle("Add Shoes").navigationBarTitleDisplayMode(.inline).alert(notSaved, isPresented: $unsaved) {}
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { adding = false } }; ToolbarItem(placement: .confirmationAction) { Button("Save", action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) } }
            }
            .presentationDetents([.medium])
        }
    }
    private func add() {
        let id = "s\(Int(Date.now.timeIntervalSince1970 * 1000))", o: [String: Any] = ["id": id, "name": name.trimmingCharacters(in: .whitespaces), "since": Day.text(.now), "start": max(0, number(start) ?? 0) * Units.length]
        Task { if await log.configure(["shoes": await stored("shoes") + [o], "shoe": id]) { adding = false } else { unsaved = true } }
    }
    private func rewrite(_ more: [String: Any] = [:], _ f: @escaping ([[String: Any]]) -> [[String: Any]]) {
        Task { if !(await log.configure(more.merging(["shoes": f(await stored("shoes"))]) { $1 })) { failed = true } }
    }
    private func change(_ id: String, _ gone: Int) {
        Task {
            var c: [String: Any] = ["shoes": await stored("shoes").map { s in s["id"] as? String == id ? s.merging(["gone": gone]) { $1 } : s }]
            if gone == 1, id == log.settings.shoe { c["shoe"] = "" }
            if !(await log.configure(c)) { failed = true }
        }
    }
    private func save(_ c: [String: Any]) { Task { if !(await log.configure(c)) { failed = true } } }
}

struct PrivacyView: View {
    var body: some View {
        List {
            Section("Who can see your activities") { Text("Only you. Contour has no accounts, no followers and no ads, and nothing is posted anywhere.") }
            Section("Where they are kept") { Text("On this iPhone, and in your iPhone’s own backup.") }
            Section { NavigationLink("Claude live link") { ClaudeView() } } footer: { Text("If you turn this on, a copy goes to your own private mailbox so Claude can read it. You can erase that copy at any time.") }
            Section { Button("Open iPhone Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } } footer: { Text("To choose what Contour may read from Apple Health: Settings, Health, Data Access & Devices, Contour.") }
        }
        .navigationTitle("Privacy Controls").navigationBarTitleDisplayMode(.inline)
    }
}

struct HelpView: View {
    var body: some View {
        List {
            Section("My workout is missing") { Text("Open the Health app and check that the workout is there. Then tap Check Apple Health Now in Settings. The phone has to be unlocked.") }
            Section("Nothing comes in at all") { Text("Open iPhone Settings, Health, Data Access & Devices, Contour, and turn everything on.") }
            Section("Two of the same workout") { Text("Open one of them, tap the dots, then Delete.") }
            Section("Changing the muscles on a workout") { Text("Open a weight training and tap the body, then tap the muscles that worked.") }
            Section("Reading a graph") { Text("Hold the graph, or slide sideways over it, to see the numbers at that spot.") }
        }
        .navigationTitle("Help").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Backup

/// Everything in one file. Putting it back only adds what is missing.
struct BackupView: View {
    @State private var file: URL?
    @State private var busy = false
    @State private var note = ""
    @State private var picking = false
    var body: some View {
        List {
            Section {
                if let file { ShareLink(item: file) { Label("Save the Backup File", systemImage: "square.and.arrow.up") } } else { Button { make() } label: { HStack { Label("Make a Backup", systemImage: "externaldrive"); if busy { Spacer(); ProgressView() } } }.disabled(busy) }
            } footer: { Text("One file with all your activities, routes, heart rate, photos and settings. Save it to Files or iCloud.") }
            Section {
                Button { picking = true } label: { Label("Restore From a File", systemImage: "arrow.counterclockwise") }.disabled(busy)
                NavigationLink { WebPage(hash: "set", title: "Older Backup", part: "x-in") } label: { Label("Restore an Older Text Backup", systemImage: "doc.plaintext") }
            } footer: { Text("Only what is missing gets added. Nothing on this iPhone is overwritten.") }
            if !note.isEmpty { Text(note) }
        }
        .navigationTitle("Backup").navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { r in if case .success(let u) = r { restore(u) } }
    }
    private func make() {
        busy = true; note = ""
        Task {
            do { file = try await DocStore.shared.backup() } catch { note = "The backup could not be made. " + error.localizedDescription }
            busy = false
        }
    }
    private static let cutKeys = ["sec", "dist", "hr", "max", "elev", "best", "line", "laps", "cad", "pow", "powm", "hz", "pp", "cal"]
    private static func trimmed(_ have: [String: Any], _ old: [String: Any]) -> Bool { have["cut"] == nil && old["cut"] is [String: Any] }
    private static func trimmed(_ have: String, _ old: String) -> Bool {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        return !have.isEmpty && trimmed(read(have), read(old))
    }
    /// Apple Health may have brought the workouts back before the backup does. This puts what the owner had added
    /// to them back, without changing anything written since. Nil when nothing is missing.
    private static func fill(_ path: String, _ have: String, _ old: String) -> String? {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        func empty(_ v: Any?) -> Bool { v == nil || v is NSNull || (v as? String)?.isEmpty == true || (v as? [Any])?.isEmpty == true }
        var o = read(have); let b = read(old); var new = false
        let keys = path.hasPrefix("runs/") ? ["title", "notes", "fav", "keep", "mus", "shoe", "rpe", "tag", "ph"] : path == "config/main" ? Array(b.keys) : []
        for k in keys {
            if empty(o[k]), !empty(b[k]) { o[k] = b[k]; new = true } else if ["shoes", "clubs", "events"].contains(k), let mine = o[k] as? [[String: Any]], let was = b[k] as? [[String: Any]] {
                let ids = Set(mine.compactMap { $0["id"] as? String }), more = was.filter { !ids.contains($0["id"] as? String ?? "") }
                if !more.isEmpty { o[k] = mine + more; new = true }
            }
        }
        if path.hasPrefix("runs/") {
            // a corrected date, time or kind
            if empty(o["mv"]), !empty(b["mv"]) { for k in ["mv", "day", "time"] where !empty(b[k]) { o[k] = b[k] }; new = true }
            if let was = b["kind"] as? String, was != o["kind"] as? String { o["kind"] = was; new = true }
            // a trimmed activity: its numbers and its short line belong to the trimmed track
            if trimmed(o, b) { for k in ["cut", "beats"] + cutKeys { o[k] = empty(b[k]) ? nil : b[k] }; new = true }
        }
        guard new, let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    private func restore(_ u: URL) {
        busy = true; note = "Reading the backup…"
        Task {
            defer { busy = false }
            let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
            guard let d = try? Data(contentsOf: u), let b = try? JSONDecoder().decode(DocStore.Backup.self, from: d) else { note = "That file is not a Contour backup."; return }
            // Tracks and photos go first, so an activity never points at something that is not there yet.
            var n = 0, bad = 0, short: Set<String> = []
            for (p, t) in b.docs where p.hasPrefix("runs/") && t.contains("\"cut\"") {
                if let have = try? await DocStore.shared.get(p), Self.trimmed(have, t) { short.insert("tracks/" + p.dropFirst(5)) }
            }
            for (p, t) in b.docs.sorted(by: { ($0.key.hasPrefix("runs/") ? 1 : 0, $0.key) < ($1.key.hasPrefix("runs/") ? 1 : 0, $1.key) }) {
                guard let have = try? await DocStore.shared.get(p) else { bad += 1; continue }
                if !have.isEmpty, !short.contains(p) {
                    guard let more = Self.fill(p, have, t) else { continue }
                    if await WebHost.shared.save(p, more) { n += 1 } else { bad += 1 }
                    continue
                }
                if await WebHost.shared.save(p, t) { n += 1 } else { bad += 1 }
            }
            note = bad > 0 ? "\(n) items put back, \(bad) could not be saved. Try again." : n == 0 ? "Everything in that backup is already here." : "Done. \(n) items put back."
        }
    }
}

struct ClaudeView: View {
    @ObservedObject private var live = LiveLink.shared
    @State private var address = ""
    @State private var problem = ""
    @State private var copied = false
    @State private var asking = false
    @State private var replacing = false
    private let make = URL(string: "https://deploy.workers.cloudflare.com/?url=https://github.com/notdale613/contour-ios/tree/main/server")!

    var body: some View {
        Form {
            if live.connected { on } else { off }
            if !problem.isEmpty { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle("Claude Live Link").navigationBarTitleDisplayMode(.inline)
        .onAppear { live.check() }
    }

    @ViewBuilder private var off: some View {
        Section {
            Link(destination: make) { Label("Make my private mailbox", systemImage: "arrow.up.forward.app.fill") }
        } header: { Text("Step 1") } footer: { Text("Opens Cloudflare, which is free. Sign in and tap Deploy. When it is done, copy the address that ends in workers.dev.") }
        Section {
            TextField("Address ending in workers.dev", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            Button { act { try await live.connect(address) } } label: { HStack { Text("Connect"); if live.busy { Spacer(); ProgressView() } } }.disabled(address.isEmpty || live.busy)
        } header: { Text("Step 2") } footer: { Text("This sends a copy of your activities, routes, heart rate, sleep and plan to your own mailbox at Cloudflare, and keeps it up to date. Photos stay on this iPhone.") }
    }

    @ViewBuilder private var on: some View {
        Section {
            LabeledContent("Status", value: live.waiting == 0 ? "Up to date" : "\(live.waiting) still to send")
            if let d = live.lastSent { LabeledContent("Last sent") { Text(d, style: .relative) } }
            if let p = live.problem { Text(p).foregroundStyle(.orange) }
        }
        Section {
            Button(copied ? "Copied" : "Copy my Claude link", systemImage: copied ? "checkmark" : "doc.on.doc.fill") {
                if let l = live.claudeLink { UIPasteboard.general.setItems([["public.utf8-plain-text": l]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)]); copied = true }
            }
        } header: { Text("Step 3") } footer: { Text("In Claude, add a custom connector and paste this link. Keep it private: anyone who has it can read your training.") }
        Section {
            Button("Replace the Claude link") { replacing = true }
                .confirmationDialog("The old link stops working at once.", isPresented: $replacing, titleVisibility: .visible) { Button("Replace it") { act { try await live.newClaudeLink(); copied = false } } }
            Button("Turn off and erase the online copy", role: .destructive) { asking = true }
                .confirmationDialog("Claude can no longer read your training. Everything on this iPhone stays.", isPresented: $asking, titleVisibility: .visible) { Button("Turn off and erase", role: .destructive) { act { try await live.disconnect() } } }
            if !problem.isEmpty { Button("Turn off on this iPhone only", role: .destructive) { live.forget(); problem = "" } }
        }
    }

    private func act(_ f: @escaping @MainActor () async throws -> Void) {
        problem = ""
        Task { do { try await f() } catch { problem = error.localizedDescription } }
    }
}
