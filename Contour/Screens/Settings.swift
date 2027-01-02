import SwiftUI
import UniformTypeIdentifiers

/// One line in Settings: a name, sometimes a second line, and what it is set to or where it goes.
struct SetRow<End: View>: View {
    let title: String
    var text = ""
    @ViewBuilder let end: End
    var body: some View {
        HStack(spacing: 12 * U) {
            VStack(alignment: .leading, spacing: 5 * U) { Text(title).font(.u(14.6)); if !text.isEmpty { Text(text).font(.u(12.6)).lineSpacing(1.6 * U).foregroundStyle(Color.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) } }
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
    private var plain: CGFloat { icon == "g-dev" ? (big ? 36 : 33.4) : big ? 31 : 33 }
    var body: some View {
        HStack(alignment: big || size == 45 ? .top : .center, spacing: big ? 5 * U : size == 32 ? 17.8 * U : 14 * U) {
            Group { if icon == "g-heart-on" { Tinted(icon, 33, .white) } else { Icon(icon, size == 32 ? plain : size == 45 ? 42.5 : size) } }.size(38)
                .pad(.leading, big ? 5 : 0).offset(y: big ? -1 * U : 0)
            VStack(alignment: .leading, spacing: (big ? 5.7 : 2.7) * U) { Text(title).font(.u(size == 45 || size == 32 ? 15 : 14.6)).frame(height: 17.4 * U); Text(text).font(.u(11.7)).lineSpacing((big ? 1.9 : 1.5) * U).foregroundStyle(Color.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                .frame(maxWidth: big ? 216 * U : nil, alignment: .leading).pad(.top, size == 45 ? 1.3 : 0).pad(.bottom, size == 45 ? 3.7 : 0)
            Spacer(minLength: 0)
            Group {
                switch mark {
                case .go: Go()
                case .tick: Tick().stroke(Color.hot, style: StrokeStyle(lineWidth: 2.2 * U)).size(19, 13).pad(.trailing, 10)
                case .none: EmptyView()
                }
            }
            .frame(maxHeight: big || size == 45 ? .infinity : nil)
        }
        .foregroundStyle(.white).pad(.horizontal, 16).pad(.vertical, big ? 15.5 : size == 45 ? 14.9 : 16).frame(minHeight: (big ? 70.8 : size == 45 ? 69.7 : 72) * U).fixedSize(horizontal: false, vertical: true).tappable()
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
                NavigationLink { RaceView() } label: { IconRow(icon: "g-shield-race", title: "Your Race Goal", text: log.raceDays == nil ? "Choose a race and a goal time" : log.raceName + ", " + Day.nice(log.settings.race), size: 45) }
                NavigationLink { PlanView() } label: { IconRow(icon: "g-shield-plan", title: "Training Plans", text: "See and change your running plan, from 5K to marathon", size: 45) }
                Strip("Account " + log.settings.name)
                NavigationLink { DevicesView() } label: { IconRow(icon: "g-dev", title: "Connect an app or device", text: "Your watch’s workouts come in through Apple Health", mark: .none) }
                NavigationLink { ClaudeView() } label: { IconRow(icon: "g-blocks", title: "AI Assistants", text: "Connect Claude for personalized conversations on your activities and training", mark: .none) }
                NavigationLink { DevicesView() } label: { SetRow("Manage apps and devices") }
                Button { host.lookNow(); looked = true } label: { SetRow(title: "Check Apple Health Now", text: looked ? host.healthStatus : "") { EmptyView() } }
                Button { naming = true } label: { SetRow("Change Name") }
                NavigationLink { BodyView() } label: { SetRow("Body Measurements", "Used to work out your effort and calories") }
                NavigationLink { HelpView() } label: { SetRow("Help") }
                Strip("Apple Health")
                NavigationLink { HealthView() } label: { IconRow(icon: "e-heart", title: "Health", text: "Your sleep, resting heart rate and fitness over time", size: 45) }
                Strip("Preferences")
                preferences
                NavigationLink { BackupView() } label: { Text("Back Up My Data") }.buttonStyle(Pill(look: .hot, height: 47, size: 14.6)).pad(.horizontal, 16).pad(.vertical, 14)
            }
            .buttonStyle(Quiet())
        }
        .background(Color.page).bar("Settings", solid: false)
        .sheet(isPresented: $naming) { NameSheet { naming = false }.presentationDetents([.medium]) }
        .alert("Could not save. Try again.", isPresented: $failed) {}
    }

    private var race: some View {
        HStack(spacing: 11 * U) {
            ZStack {
                // a moulded coin: a raised rim, and the middle pressed in
                Seal().fill(LinearGradient(colors: [Color(hex: 0xFF6A3A), Color(hex: 0xC92E08)], startPoint: .topLeading, endPoint: .bottomTrailing).shadow(.inner(color: .black.opacity(0.35), radius: 1.5 * U, x: -U, y: -1.5 * U)))
                Seal().fill(LinearGradient(colors: [Color(hex: 0xE8481A), Color(hex: 0x9E1C02)], startPoint: .topLeading, endPoint: .bottomTrailing).shadow(.inner(color: Color(hex: 0x5E1200).opacity(0.75), radius: 6 * U, x: -2 * U, y: -3 * U)).shadow(.inner(color: Color(hex: 0x7A1A02).opacity(0.7), radius: 1.5 * U, x: U, y: 1.5 * U))).padding(4.5 * U)
                // the light on the lacquer
                Seal().fill(RadialGradient(colors: [Color(hex: 0xFFC2A0).opacity(0.55), .clear], center: UnitPoint(x: 0.27, y: 0.2), startRadius: 0, endRadius: 40 * U)).padding(5 * U)
                Seal().stroke(LinearGradient(colors: [Color(hex: 0xFFB08C).opacity(0.75), .clear, Color(hex: 0xFF7A48).opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1 * U).padding(1.2 * U)
                VStack(spacing: -7 * U) { if let d = log.raceDays { Text("RACE IN").font(.u(9, .bold)).foregroundStyle(Color(hex: 0xFFD5C1)); Text("\(d)").font(.u(d > 99 ? 36 : 47, .heavy)).foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE3D6)], startPoint: .top, endPoint: .bottom)); Text(d == 1 ? "DAY" : "DAYS").font(.u(9, .bold)).foregroundStyle(Color(hex: 0xFFD5C1)) } else { Icon("g-flag-on", 34).colorMultiply(.white) } }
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
        choice("Default Maps", "For the feed and your activities", picture, [("standard", "Standard"), ("satellite", "Satellite")]) { picture = $0 }
        choice("Feed Ordering", "Change how activities are ordered in your feed", order, [("new", "Latest"), ("old", "Oldest"), ("long", "Longest")]) { order = $0 }
        NavigationLink { ZonesView() } label: { SetRow("Training Zones", "Customize your training zones") }
        NavigationLink { ShoesView() } label: { SetRow("Gear") }
        NavigationLink { GoalsView() } label: { SetRow("Weekly Goals") }
        NavigationLink { StatsView() } label: { SetRow("Statistics") }
        NavigationLink { DetailView(what: "trophies") } label: { SetRow("Trophies") }
        NavigationLink { HealthView() } label: { SetRow("Health Data") }
        NavigationLink { NoticesView() } label: { SetRow("Notifications", "What happened lately, nothing is sent to you") }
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
        let recent = Day.text(Day.add(.now, -90)), names = Set(log.runs.filter { $0.day > recent && !$0.from.isEmpty && !["Typed in", "Timed in Contour"].contains($0.from) }.map(\.from)).sorted()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Strip("Manage devices")
                Group {
                    Link(destination: URL(string: "https://support.apple.com/108779")!) { IconRow(icon: "g-dev", title: "Connect a new device", text: "Let your watch’s app save its workouts to Apple Health.", big: true) }
                    ForEach(names, id: \.self) { IconRow(icon: "g-dev", title: $0, text: "Workouts come in by themselves", mark: .tick, big: true) }
                    Strip("Tools")
                    NavigationLink { ClaudeView() } label: { IconRow(icon: "g-blocks", title: "AI Assistants", text: live.connected ? "Claude can read your training" : "Connect Claude for personalized conversations on your activities and training", mark: live.connected ? .tick : .go, big: true) }
                    Strip("Services")
                    Button { host.lookNow(); looked = true } label: { IconRow(icon: "g-heart-on", title: "Health", text: looked && !host.healthStatus.isEmpty ? host.healthStatus : names.isEmpty ? "Look for workouts now" : "Connected with Apple Health", mark: names.isEmpty ? .go : .tick, big: true) }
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
    /// What is filled in now, as text. When it differs from how the page opened, leaving asks first.
    let title: String, now: String, save: @MainActor () async -> String?
    @State private var first: String?
    @State private var open = false
    @State private var leaving = false
    @Environment(\.dismiss) private var dismiss
    @State private var problem = ""
    @State private var busy = false
    func body(content: Content) -> some View {
        content.navigationTitle(title).navigationBarTitleDisplayMode(.inline).scrollDismissesKeyboard(.interactively)
            // what the page fills in by itself while it opens is no change
            .onChange(of: now, initial: true) { _, v in if !open { first = v } }
            .task { try? await Task.sleep(for: .seconds(0.4)); open = true }
            .navigationBarBackButtonHidden(changed || busy)
            .alert("Leave without saving?", isPresented: $leaving) { Button("Leave", role: .destructive) { dismiss() }; Button("Keep Editing", role: .cancel) {} }
            .toolbar { if changed || busy { ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.backward") { leaving = true }.disabled(busy) } } }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save") { busy = true; Task { if let p = await save() { problem = p } else { dismiss() }; busy = false } }.disabled(busy) } }
            .alert(problem, isPresented: Binding(get: { !problem.isEmpty }, set: { if !$0 { problem = "" } })) {}
    }
    private var changed: Bool { open && first != now }
}
private let notSaved = "Could not save. Try again."
func number(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
func plain(_ v: Double, _ digits: Int = 1) -> String { v > 0 ? v.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never)) : "" }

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
    /// The unit the distance was filled in with. It can be changed on another tab while this page is open.
    @State private var metric = Units.metric
    private var length: Double { metric ? 1000 : 1609.344 }
    var body: some View {
        let w = log.week(Day.monday(.now)).filter { $0.kind == "run" }
        Form {
            Section { Field(name: "Runs", text: $runs, unit: "a week"); Field(name: "Distance", text: $dist, unit: (metric ? "km" : "mi") + " a week") } header: { Text("Weekly goal") } footer: { Text("Leave a field empty to remove it. When both are filled in, the ring counts runs.") }
            Section("This week so far") { LabeledContent("Runs", value: "\(w.count)"); LabeledContent("Distance", value: Units.distance(w.reduce(0) { $0 + $1.dist }, 1)) }
        }
        .once { metric = log.settings.metric; runs = log.settings.weekRuns > 0 ? "\(log.settings.weekRuns)" : ""; dist = plain(log.settings.week / length) }
        .modifier(SaveBar(title: "Weekly Goals", now: runs + "|" + dist) {
            let n = runs.isEmpty ? 0 : number(runs) ?? -1, d = dist.isEmpty ? 0 : number(dist) ?? -1
            guard (0...50).contains(n), n.rounded() == n, (0...500).contains(d) else { return "Check the numbers." }
            return await log.configure(["weekN": n > 0 ? Int(n) as Any : NSNull() as Any, "week": d > 0 ? (d * length) as Any : NSNull() as Any]) ? nil : notSaved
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
        .once {
            let c = log.settings, g = Int(c.goal); on = log.raceDays != nil; if on { day = Day.date(c.race) }
            dist = [5000, 10000, 21097.5, 42195].min { abs($0 - c.raceDist) < abs($1 - c.raceDist) } ?? 42195; h = min(11, g / 3600); m = g / 60 % 60; s = g % 60
        }
        .modifier(SaveBar(title: "Race Goal", now: on ? "\(Day.text(day)) \(dist) \(h) \(m) \(s)" : "off") {
            let g = h * 3600 + m * 60 + s
            if on, g > 0, dist / Double(g) > ([5000.0: 6.65, 10000: 6.4, 21097.5: 6.25][dist] ?? 5.9) { return "That goal is faster than the world record." }
            // the same limits as the plan uses
            let most = [5000.0: 3599, 10000: 7199, 21097.5: 17999][dist] ?? 35999
            if on, g > most { return "That goal time is too long for this distance. Check the hours and minutes." }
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
    @State private var metric = Units.metric
    var body: some View {
        Form {
            Section { Field(name: "Highest heart rate", text: $top, unit: "bpm"); Field(name: "Resting heart rate", text: $rest, unit: "bpm") } footer: { Text("Used for Relative Effort.") }
            Section { Field(name: "Weight", text: $weight, unit: metric ? "kg" : "lb") } footer: { Text("Used for the calories of activities that came without them.") }
        }
        .once { metric = log.settings.metric; top = plain(log.settings.max, 0); rest = plain(log.settings.rest, 0); weight = plain(log.settings.kilos * (log.settings.metric ? 1 : 2.20462)) }
        .modifier(SaveBar(title: "Body Measurements", now: top + "|" + rest + "|" + weight) {
            guard let a = number(top), let b = number(rest), (120...230).contains(a), (25...110).contains(b), b < a - 30 else { return "Check the heart rates." }
            let k = weight.isEmpty ? 0 : (number(weight) ?? -1) / (metric ? 1 : 2.20462)
            guard k == 0 || (25...300).contains(k) else { return "Check the weight." }
            return await log.configure(["max": Int(a), "rest": Int(b), "kg": k > 0 ? (k * 100).rounded() / 100 as Any : NSNull() as Any]) ? nil : notSaved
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
        .once { z = log.settings.zones.map { plain($0, 0) } }
        .modifier(SaveBar(title: "Training Zones", now: z.joined(separator: "|")) {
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
    @State private var leaving = false
    @State private var adding = false
    @State private var renaming: Shoe?
    @State private var dropping: Shoe?
    @State private var unsaved = false
    @State private var unclear = false
    @State private var nameless = false
    @State private var name = ""
    @State private var start = ""
    @State private var failed = false
    @State private var busy = false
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
            Button("Save") { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { rewrite { $0.map { $0["id"] as? String == s.id ? $0.merging(["name": n]) { $1 } : $0 } } } }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .confirmationDialog("Delete these shoes?", isPresented: Binding(get: { dropping != nil }, set: { if !$0 { dropping = nil } }), titleVisibility: .visible, presenting: dropping) { s in
            Button("Delete", role: .destructive) { rewrite(s.id == log.settings.shoe ? ["shoe": ""] : [:]) { $0.filter { $0["id"] as? String != s.id } } }
        } message: { _ in Text("Your activities stay. To keep the distance, retire the pair instead.") }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") { name = ""; start = ""; adding = true } } }
        .sheet(isPresented: $adding) {
            NavigationStack {
                Form { TextField("Name of the pair", text: $name); Field(name: "Already worn", text: $start, hint: "0", unit: Units.short) }
                    .navigationTitle("Add Shoes").navigationBarTitleDisplayMode(.inline).alert(notSaved, isPresented: $unsaved) {}.alert("Give the pair a name first.", isPresented: $nameless) {}.alert("Write the distance already worn as a number, like 120.", isPresented: $unclear) {}
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if begun { leaving = true } else { adding = false } } }; ToolbarItem(placement: .confirmationAction) { Button("Save", action: add).disabled(busy) } }
                    .interactiveDismissDisabled(begun || busy).alert("Discard these shoes?", isPresented: $leaving) { Button("Discard", role: .destructive) { adding = false }; Button("Keep Editing", role: .cancel) {} }
            }
            .presentationDetents([.medium])
        }
    }
    private var begun: Bool { !name.isEmpty || !start.isEmpty }
    private func add() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { nameless = true; return }
        let worn = number(start); guard start.trimmingCharacters(in: .whitespaces).isEmpty || (worn ?? -1) >= 0 else { unclear = true; return }
        let id = "s\(Int(Date.now.timeIntervalSince1970 * 1000))", o: [String: Any] = ["id": id, "name": name.trimmingCharacters(in: .whitespaces), "since": Day.text(.now), "start": (worn ?? 0) * Units.length]
        busy = true
        Task { defer { busy = false }; if await log.rewrite("shoes", ["shoe": id], { $0 + [o] }) { adding = false } else { unsaved = true } }
    }
    private func rewrite(_ more: [String: Any] = [:], _ f: @escaping ([[String: Any]]) -> [[String: Any]]) {
        Task { if !(await log.rewrite("shoes", more, f)) { failed = true } }
    }
    private func change(_ id: String, _ gone: Int) {
        Task {
            let more: [String: Any] = gone == 1 && id == log.settings.shoe ? ["shoe": ""] : [:]
            if !(await log.rewrite("shoes", more) { $0.map { s in s["id"] as? String == id ? s.merging(["gone": gone]) { $1 } : s } }) { failed = true }
        }
    }
    private func save(_ c: [String: Any]) { Task { if !(await log.configure(c)) { failed = true } } }
}

struct PrivacyView: View {
    @ObservedObject private var live = LiveLink.shared
    var body: some View {
        List {
            Section("Who can see your activities") { Text("Only you. Contour has no accounts, no followers and no ads, and nothing is posted anywhere.") }
            Section("Where they are kept") { Text(live.connected ? "On this iPhone, in your iPhone’s own backup, and a copy in your private mailbox for Claude." : "On this iPhone, and in your iPhone’s own backup.") }
            Section { NavigationLink("Claude live link") { ClaudeView() } } footer: { Text("If you turn this on, a copy goes to your own private mailbox so Claude can read it. You can erase that copy at any time.") }
            Section("Maps and place names") { Text("To draw the map under a route and to name the town, the iPhone asks Apple for that place. Nothing else about the activity goes with it.") }
            Section { Button("Open iPhone Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } } footer: { Text("To choose what Contour may read from Apple Health: Settings, Health (on newer iPhones under Apps), Data Access & Devices, Contour.") }
        }
        .navigationTitle("Privacy Controls").navigationBarTitleDisplayMode(.inline)
    }
}

struct HelpView: View {
    var body: some View {
        List {
            Section("My workout is missing") { Text("Open the Health app and check that the workout is there. Then tap Check Apple Health Now in Settings. The phone has to be unlocked.") }
            Section("Nothing comes in at all") { Text("Open iPhone Settings, Health (on newer iPhones under Apps), Data Access & Devices, Contour, and turn everything on.") }
            Section("Two of the same workout") { Text("Open one of them, tap the dots, then Delete.") }
            Section("I deleted a workout by mistake") { Text("In Settings, open Restore a Backup, then tap Bring Back Deleted Workouts.") }
            Section("Changing the muscles on a workout") { Text("Open a weight training and tap the body, then tap the muscles that worked.") }
            Section("Reading a graph") { Text("Hold the graph, or slide sideways over it, to see the numbers at that spot.") }
        }
        .navigationTitle("Help").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Backup

/// Everything in one file. Putting it back only adds what is missing.
struct BackupView: View {
    @State private var reviving = false
    @State private var file: URL?
    @State private var busy = false
    @State private var note = ""
    @State private var picking = false
    var body: some View {
        List {
            Section {
                if let file { ShareLink(item: file) { Label("Save the Backup File", systemImage: "square.and.arrow.up") } } else { Button { make() } label: { HStack { Label("Make a Backup", systemImage: "externaldrive"); if busy { Spacer(); ProgressView() } } }.disabled(busy) }
            } footer: { Text("One file with all your activities, routes, heart rate, photos and settings, but not the link to Claude. Save it to Files or iCloud.") }
            Section {
                Button {
                    #if DEBUG
                    // the tests cannot use Apple's file chooser: they put back the backup that was just made
                    if Demo.on, let file { return restore(file) }
                    #endif
                    picking = true
                } label: { Label("Restore From a File", systemImage: "arrow.counterclockwise") }.disabled(busy)
                NavigationLink { WebPage(hash: "set", title: "Older Backup", part: "x-in") } label: { Label("Restore an Older Text Backup", systemImage: "doc.plaintext") }
            } footer: { Text("What is missing gets added, and what you wrote on this iPhone stays. Activities you had trimmed or deleted before the backup are trimmed or deleted again.") }
            Section {
                Button { reviving = true } label: { Label("Bring Back Deleted Workouts", systemImage: "arrow.uturn.backward") }.disabled(busy)
                    .confirmationDialog("Every workout you deleted that is still in Apple Health comes back the way Apple Health has it, without the name, notes, photos or anything else you added.", isPresented: $reviving, titleVisibility: .visible) { Button("Bring Them Back") { revive() } }
            }
            if !note.isEmpty { Text(note) }
        }
        .navigationTitle("Backup").navigationBarTitleDisplayMode(.inline)
        // what came of it is said on this page, so it stays until it is done
        .navigationBarBackButtonHidden(busy)
        // a backup made earlier may miss what came in since
        .onAppear { if !busy { file = nil } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { r in if case .success(let u) = r { restore(u) } else { note = "That file could not be opened. Try again." } }
    }
    private func revive() {
        busy = true; note = ""
        Task { note = await WebHost.shared.revive() ? "Done. What you deleted comes in again when Apple Health can be read." : "Could not save. Try again."; busy = false }
    }
    private func make() {
        busy = true; note = ""
        Task {
            do { file = try await DocStore.shared.backup() } catch { note = "The backup could not be made. " + error.localizedDescription }
            busy = false
        }
    }
    private func restore(_ u: URL) {
        busy = true; note = "Reading the backup…"
        Task {
            defer { busy = false }
            let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
            guard let b = await Task.detached(priority: .userInitiated, operation: { (try? Data(contentsOf: u, options: .mappedIfSafe)).flatMap { BackupFile($0) } }).value else { note = "That file is not a Contour backup."; return }
            await WebHost.shared.hold(true); defer { Task { await WebHost.shared.hold(false) } }
            // Tracks and photos go first, so an activity never points at something that is not there yet.
            let same = b.phone == DocStore.phone
            var n = 0, bad = 0, away = 0, short: Set<String> = []
            for p in b.names where !same && p.hasPrefix("runs/") {
                guard let t = b[p], t.contains("\"cut\"") || t.contains("\"dk\"") || t.contains("\"sk\"") else { continue }
                if let have = try? await DocStore.shared.get(p), Merge.trimmed(have, t) || Merge.corrected(have, t) { short.insert("tracks/" + p.dropFirst(5)) }
            }
            for p in b.names.filter({ !$0.hasPrefix("runs/") }) + b.names.filter({ $0.hasPrefix("runs/") }) {
                if p == DocStore.extra { n += DocStore.choose(b[p] ?? ""); continue }
                guard let t = b[p] else { bad += 1; continue }
                // a workout can come in at the same moment: then it is read and filled in again
                var left = 4, done = false
                while !done, left > 0, let have = try? await DocStore.shared.get(p) {
                    left -= 1
                    if !have.isEmpty, !short.contains(p) {
                        guard let more = Merge.fill(p, have, t, same: same) else { done = true; break }
                        done = await WebHost.shared.swap(p, have, more)
                    } else { done = await WebHost.shared.swap(p, have, t) }
                    if done { n += 1 }
                }
                if !done { bad += 1 }
            }
            // what was deleted before the backup stays deleted, also when Apple Health brought it back in the meantime
            if !same, let gone = b["config/gone"] {
                var here: [String: String] = [:]
                for r in Log.shared.runs { if let t = try? await DocStore.shared.get("runs/" + r.id) { here[r.id] = t } }
                for id in Merge.unwanted(gone: gone, runs: here, keep: Set(b.names.filter { $0.hasPrefix("runs/") }.map { String($0.dropFirst(5)) })) { if await Log.shared.drop(id) { away += 1 } else { bad += 1 } }
            }
            let gone = away > 0 ? " \(away) that you had deleted before \(away == 1 ? "is" : "are") gone again." : ""
            file = nil // the log has changed, so a backup made before is no longer the newest
            note = bad > 0 ? "\(n) items put back, \(bad) could not be saved. Try again." : n == 0 && away == 0 ? "Everything in that backup is already here." : "Done. \(n) items put back." + gone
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
    /// Erasing was tried and did not work.
    @State private var stuck = false
    @State private var giving = false
    private let make = URL(string: "https://deploy.workers.cloudflare.com/?url=https://github.com/notdale613/contour-ios/tree/main/server")!

    var body: some View {
        Form {
            if live.connected { on } else { if let p = live.problem { Section { Text(p).foregroundStyle(.orange) } }; off }
            if !problem.isEmpty { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle("Claude Live Link").navigationBarTitleDisplayMode(.inline)
        .onAppear { live.check() }
    }

    @ViewBuilder private var off: some View {
        Section {
            Link(destination: make) { Label("Make my private mailbox", systemImage: "arrow.up.forward.app.fill") }
        } header: { Text("Step 1") } footer: { Text("Opens Cloudflare, which is free. Sign in and tap Deploy. It may ask for a GitHub account, which is free too. When it is done, copy the address that ends in workers.dev.") }
        Section {
            TextField("Address ending in workers.dev", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            Button { act { try await live.connect(address) } } label: { HStack { Text("Connect"); if live.busy { Spacer(); ProgressView() } } }.disabled(address.isEmpty || live.busy)
        } header: { Text("Step 2") } footer: { Text("This sends a copy of your log to your own mailbox at Cloudflare, and keeps it up to date: activities, routes, heart rate, sleep, plan, posts, comments, your name, shoes, goals, clubs and events. Photos stay on this iPhone.") }
    }

    @ViewBuilder private var on: some View {
        Section {
            LabeledContent("Status", value: live.waiting == 0 ? "Up to date" : "\(live.waiting) still to send")
            if let d = live.lastSent { LabeledContent("Last sent") { Text(d, style: .relative) } }
            if let p = live.problem { Text(p).foregroundStyle(.orange) }
        } footer: { Text("New workouts are sent by themselves, also while Contour is closed. That can take a while when the iPhone is locked or offline. Opening Contour sends everything at once.") }
        Section {
            Button(copied ? "Copied" : "Copy my Claude link", systemImage: copied ? "checkmark" : "doc.on.doc.fill") {
                if let l = live.claudeLink { UIPasteboard.general.setItems([["public.utf8-plain-text": l]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)]); copied = true; Task { try? await Task.sleep(for: .seconds(600)); copied = false } }
            }
            if let l = live.claudeLink { ShareLink(item: l) { Label("Send it to my computer", systemImage: "square.and.arrow.up") } }
        } header: { Text("Step 3") } footer: { Text("In Claude, add a custom connector and paste this link. A copied link stays for 10 minutes, and only on this iPhone. Keep it private: anyone who has it can read your training.") }
        Section {
            Button("Replace the Claude link") { replacing = true }
                .confirmationDialog("The old link stops working at once.", isPresented: $replacing, titleVisibility: .visible) { Button("Replace it") { act { try await live.newClaudeLink(); copied = false } } }
            Button("Turn off and erase the online copy", role: .destructive) { asking = true }
                .confirmationDialog("Claude can no longer read your training. Everything on this iPhone stays.", isPresented: $asking, titleVisibility: .visible) { Button("Turn off and erase", role: .destructive) { act { do { try await live.disconnect(); stuck = false } catch { stuck = live.connected; throw error } } } }
            if stuck {
                Button("Turn off on this iPhone only", role: .destructive) { giving = true }
                    .confirmationDialog("The online copy stays, and the old Claude link keeps working. This iPhone can then never erase it. Only deleting the mailbox at Cloudflare does.", isPresented: $giving, titleVisibility: .visible) { Button("Turn off anyway", role: .destructive) { live.forget(); problem = ""; stuck = false } }
            }
        }
    }

    private func act(_ f: @escaping @MainActor () async throws -> Void) {
        problem = ""
        Task { do { try await f() } catch { problem = error.localizedDescription } }
    }
}
