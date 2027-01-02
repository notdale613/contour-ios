import SwiftUI

struct ActivityView: View {
    let id: String
    @EnvironmentObject private var log: Log
    @State private var track: Track?
    @State private var traces: Traces?
    @State private var byTime = false
    @State private var editing = false
    @State private var more = false
    @State private var choosing = false
    @State private var map = false
    @State private var dropping = false
    @Environment(\.dismiss) private var dismiss
    /// How the page began. A route that comes in while it is being read waits for the next visit, so the page stays where it is.
    @State private var flat: Bool?
    @State private var failed = false
    @State private var stays = false
    @ObservedObject private var places = Places.shared
    private var run: Run? { log.runs.first { $0.id == id } }

    var body: some View {
        Group {
            if let run { page(run) } else { Empty(art: "e-find", title: "Not here", text: "This activity was deleted, or joined with the same one from your watch.").frame(maxHeight: .infinity) }
        }
        .background(Color.page.ignoresSafeArea())
        .navigationTitle("").navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
        .task(id: reload) {
            guard let t = await log.track(id) else { return }
            let split = Units.length, made = await Task.detached(priority: .userInitiated) { Traces.make(t, split: split) }.value
            guard !Task.isCancelled else { return }
            track = t; traces = made
        }
        .toolbar {
            if let run {
                ToolbarItem(placement: .topBarTrailing) {
                    let on = log.saved(run)
                    Button { Task { if !(await log.bookmark(run, track)) { failed = true } } } label: {
                        if map { HStack(spacing: 3 * U) { Icon(on ? "g-mark-on" : "g-mark-off", 25.2); Text(on ? "Saved" : "Save Route").font(.u(12.5, .bold)).foregroundStyle(.white) }.padding(.horizontal, 9.5 * U) } else { BarIcon(on ? "g-mark-on" : "g-mark-off") }
                    }
                    .accessibilityLabel(on ? "Remove from saved" : run.line.isEmpty ? "Bookmark" : "Save Route")
                }
                Gap(place: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit Activity", systemImage: "pencil") { editing = true }
                        if run.kind == "strength" { Button("Change Muscles", systemImage: "figure.strengthtraining.traditional") { choosing = true } }
                        Button(!run.line.isEmpty ? "Trim, Photos, Shoes and Date" : run.dist > 0 ? "Distance, Time, Photos and More" : "Time, Photos and More", systemImage: "slider.horizontal.3") { more = true }
                        Button("Delete", systemImage: "trash", role: .destructive) { dropping = true }
                    } label: { BarIcon("g-dots", 31) }.accessibilityLabel("More")
                }
            }
        }
        .sheet(isPresented: $editing) { if let run { EditSheet(run: run) { editing = false } } }
        .sheet(isPresented: $choosing) { if let run { MuscleSheet(run: run) { choosing = false }.presentationDetents([.large]) } }
        .fullScreenCover(isPresented: $more, onDismiss: { Task { try? await Task.sleep(for: .seconds(0.8)); await log.renew(id); if run == nil { dismiss() } } }) { WebEditor(hash: "run-" + id).task { if let run { await log.claim(run) } } }
        .confirmationDialog("Delete this activity?", isPresented: $dropping, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { if await log.drop(id) { dismiss() } else { stays = true } } }
        } message: { Text(id.hasPrefix("a") ? "Its photos and comments go too. So do its name, notes and anything else you added. It stays in Apple Health, and Contour only brings it back when you ask for it under Restore a Backup." : "Its photos and comments go too. It is only in Contour, so this cannot be undone.") }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { if let run { places.want(run); if flat == nil { flat = run.line.isEmpty } } }
        .alert("Could not save. Try again.", isPresented: $failed) {}
        .alert("Could not delete it. Try again.", isPresented: $stays) {}
    }
    /// The recorded curves change only when the activity was cut or its length changed, not with its name.
    private var reload: String { "\(id) \(run?.sec ?? 0) \(run?.dist ?? 0) \(run?.line.count ?? 0) \(run?.hr ?? 0) \(run?.max ?? 0) \(run?.elev ?? 0) \(Units.metric)" }

    @ViewBuilder private func page(_ r: Run) -> some View {
        if flat ?? r.line.isEmpty {
            // Not lazy on purpose: the page is short, and rows that guess their height make scrolling jump.
            ScrollView { VStack(spacing: 0) { top(r); panel(r).background(Color.page, in: UnevenRoundedRectangle(topLeadingRadius: 14 * U, topTrailingRadius: 14 * U, style: .continuous)).pad(.top, -14) } }.ignoresSafeArea(edges: .top)
        } else { RouteStage(run: r, track: track, open: $map) { panel(r) } }
    }

    private func panel(_ r: Run) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(Color(hex: 0x5C5A55)).size(36, 5).wide(.center).pad(.top, 8)
                Who(line: ([Day.when(r.day, r.time), places.name(r)].filter { !$0.isEmpty }).joined(separator: " · "), icon: Art.kind(r.kind)).pad(.top, 31)
                Text(r.name).font(.u(22.4, .bold)).pad(.top, 25.5)
                if !r.notes.isEmpty { Text(r.notes).font(.u(14.6)).foregroundStyle(Color.soft).pad(.top, 10) }
                Grid(horizontalSpacing: 0, verticalSpacing: 17 * U) {
                    let n = Array(numbers(r).prefix(6))
                    ForEach(Array(stride(from: 0, to: n.count, by: 2)), id: \.self) { i in GridRow { cell(n[i]); if i + 1 < n.count { cell(n[i + 1]) } else { Color.clear.frame(height: 1) } } }
                }
                .pad(.top, 26)
                if !r.from.isEmpty { HStack(spacing: 12 * U) { Icon(r.from == "Typed in" ? "g-pen" : "g-dev", 24); Text(r.from).font(.u(14.6)) }.frame(height: 44 * U).pad(.top, 10.5) }
                if let s = log.settings.shoes.first(where: { $0.id == r.shoe }) { HStack(spacing: 12 * U) { Icon("g-walk", 24); Text(s.name).font(.u(14.6)) }.frame(height: 44 * U) }
                Private().pad(.top, 14)
                Shots(ids: r.photos, opens: true)
            }
            .pad(.horizontal, 16)
            Social(run: r).pad(.vertical, 12)
            let rest = Array(numbers(r).dropFirst(6))
            if !rest.isEmpty {
                rule
                Grid(horizontalSpacing: 0, verticalSpacing: 17 * U) { ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in GridRow { cell(rest[i]); if i + 1 < rest.count { cell(rest[i + 1]) } else { Color.clear.frame(height: 1) } } } }.pad(.horizontal, 16).pad(.vertical, 18)
            }
            if let traces { more(r, traces) }
            if let laps = track?.laps, laps.count > 1 { rule; LapList(run: r, laps: laps, stamp: log.stamp) }
            if !r.beats.isEmpty { rule; ZoneList(run: r, limits: log.settings.zones) }
            if !r.best.isEmpty { rule; BestList(run: r) }
        }
        .foregroundStyle(.white).pad(.bottom, 40)
    }
    private func cell(_ n: (String, String)) -> some View { Num(name: n.0, value: n.1, align: .center).wide(.center) }
    private var rule: some View { Color.black.frame(height: 3 * U) }

    @ViewBuilder private func top(_ r: Run) -> some View {
        if r.kind == "strength" {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(hex: 0x0B0B0B), Color(hex: 0x262626)], startPoint: .top, endPoint: .bottom)
                Button { choosing = true } label: { Figure(muscles: r.muscles).size(174.8, 238) }.buttonStyle(.plain).offset(x: 74.1 * U, y: 96 * U)
                Button(r.muscles.isEmpty ? "Pick muscles" : "Change muscles") { choosing = true }.buttonStyle(Pill(look: .grey, height: 31, size: 11.6, wide: false)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 16 * U).padding(.bottom, 26 * U)
            }
            .frame(height: 355 * U)
        } else {
            Topo().frame(height: 204 * U).overlay { Icon(Art.kind(r.kind), 54).offset(y: 24 * U).opacity(0.8) }
        }
    }

    private func numbers(_ r: Run) -> [(String, String)] {
        var a: [(String, String)] = []
        func add(_ n: String, _ v: Double?, _ f: (Double) -> String) { if let v { a.append((n, f(v))) } }
        if r.dist > 0 { a.append(("Distance", Units.distance(r.dist))); a.append(r.onFoot ? ("Avg Pace", Units.pace(r.sec, r.dist)) : ("Avg Speed", Units.speed(r.sec, r.dist))) }
        a.append((r.dist > 0 ? "Moving Time" : "Time", Units.clock(r.sec)))
        add("Elevation Gain", r.elev) { Units.climb($0) }; add("Calories", r.cal) { "\(Int($0).formatted()) Cal" }; add("Calories", log.calories(r)) { "About \(Int($0).formatted()) Cal" }
        add("Avg Heart Rate", r.hr) { "\(Int($0)) bpm" }; add("Max Heart Rate", r.max) { "\(Int($0)) bpm" }
        let l = log.load(r); if l >= 1 { a.append(("Relative Effort", "\(Int(l.rounded()))")) }
        add("Avg Power", r.pow) { "\(Int($0)) W" }; add("Cadence", r.cad) { "\(Int($0)) spm" }; add("Steps", r.steps) { Int($0).formatted() }
        add("Temperature", r.temp) { Units.temp($0) }
        if let m = ["race": "Race", "long": "Long Run", "workout": "Workout"][r.mark] { a.append(("Marked As", m)) }
        if r.felt > 0 { a.append(("How Hard It Felt", "\(r.felt) of 10")) }
        return a
    }

    @ViewBuilder private func more(_ r: Run, _ t: Traces) -> some View {
        if t.splits.count > 1 { rule; SplitList(run: r, splits: t.splits) }
        if !t.list.isEmpty {
            if t.hasFar { rule; Picker("Along", selection: $byTime) { Text("Distance").tag(false); Text("Time").tag(true) }.pickerStyle(.segmented).padding(.horizontal, 16 * U).pad(.vertical, 12) }
            ForEach(t.list) { TraceCard(trace: $0, run: r, byTime: byTime, metres: t.metres, seconds: t.seconds).pad(.horizontal, 16).pad(.vertical, 18); rule }
        }
    }
}

private struct Part<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View { VStack(alignment: .leading, spacing: 12 * U) { Text(title).font(.u(16.8, .bold)); content }.wide().pad(.horizontal, 16).pad(.vertical, 18) }
}

private struct SplitList: View {
    let run: Run, splits: [Track.Split]
    var body: some View {
        let pace = splits.map { $0.sec / max($0.length, 1) }, fast = pace.min() ?? 1
        Part(title: "Splits") {
            HStack(spacing: 8 * U) { row(Units.short, run.onFoot ? "Pace" : "Time", nil, "Elev", "HR") }.font(.u(11)).foregroundStyle(Color.dim)
            ForEach(Array(splits.enumerated()), id: \.element.id) { i, s in
                HStack(spacing: 8 * U) {
                    row(s.length < Units.length * 0.98 ? (s.length / Units.length).formatted(.number.precision(.fractionLength(2))) : "\(s.id)", Units.clock(run.onFoot ? pace[i] * Units.length : s.sec), fast / max(pace[i], 0.001), s.climb.map { Units.climb($0) } ?? "–", s.hr.map { "\(Int($0.rounded()))" } ?? "–")
                }
                .font(.u(13.4)).monospacedDigit().accessibilityElement(children: .combine)
            }
        }
    }
    @ViewBuilder private func row(_ a: String, _ b: String, _ bar: Double?, _ c: String, _ d: String) -> some View {
        Text(a).frame(width: 34 * U, alignment: .leading); Text(b).frame(width: 46 * U, alignment: .leading)
        ZStack(alignment: .leading) { Color.clear; if let bar { RoundedRectangle(cornerRadius: 2 * U).fill(Color(hex: 0x5B8FD6)).frame(width: pt(max(6.0, 150.0 * bar))) } }.frame(width: 150 * U, height: 14 * U)
        Text(c).frame(maxWidth: .infinity, alignment: .trailing).lineLimit(1); Text(d).frame(width: 30 * U, alignment: .trailing)
    }
}

private struct LapList: View {
    let run: Run, laps: [Track.Lap], stamp: String
    var body: some View {
        Part(title: "Laps") {
            ForEach(Array(laps.enumerated()), id: \.offset) { i, l in
                HStack {
                    Text("\(i + 1)").foregroundStyle(Color.dim).frame(width: 26 * U, alignment: .leading)
                    Text(Units.distance(l.dist ?? 0)).wide(); Text(Units.clock(l.sec ?? 0)).wide()
                    if run.onFoot, let d = l.dist, d > 0 { Text(Units.pace(l.sec ?? 0, d)).wide(.trailing) }
                }
                .font(.u(13.4)).monospacedDigit()
            }
        }
    }
}

private struct ZoneList: View {
    let run: Run, limits: [Double]
    private let names = ["Endurance", "Moderate", "Tempo", "Threshold", "Anaerobic"], colors: [UInt32] = [0xF2B8BF, 0xE58592, 0xD5475C, 0xB02A40, 0x7E1428]
    var body: some View {
        let z = zones, all = max(z.reduce(0, +), 1)
        Part(title: "Heart Rate Zones") {
            ForEach(0..<5, id: \.self) { i in
                HStack(spacing: 8 * U) {
                    Text("Z\(i + 1) \(names[i])").frame(width: 104 * U, alignment: .leading)
                    ZStack(alignment: .leading) { Color.clear; RoundedRectangle(cornerRadius: 2 * U).fill(Color(hex: colors[i])).frame(width: pt(max(2.0, 130.0 * z[i] / all))) }.frame(width: 130 * U, height: 14 * U)
                    Text(Units.clock(z[i])).wide(.trailing); Text((z[i] / all).formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(Color.dim).frame(width: 36 * U, alignment: .trailing)
                }
                .font(.u(12.4)).monospacedDigit().accessibilityElement(children: .combine)
            }
        }
    }
    private var zones: [Double] {
        var out: [Double] = [0, 0, 0, 0, 0]
        for (i, sec) in run.beats.enumerated() {
            let beat = Double(run.beatFrom + i)
            out[min(4, limits.filter { beat >= $0 }.count)] += sec
        }
        return out
    }
}

let bestOrder = ["400 m", "Half mile", "1 km", "1 mile", "2 mile", "5K", "10K", "15K", "10 mile", "20K", "Half marathon", "Marathon"]
func bestSort(_ a: String, _ b: String) -> Bool { (bestOrder.firstIndex(of: a) ?? 99, a) < (bestOrder.firstIndex(of: b) ?? 99, b) }

private struct BestList: View {
    let run: Run
    var body: some View {
        Part(title: "Best Efforts") {
            ForEach(run.best.keys.sorted(by: bestSort), id: \.self) { k in HStack { Text(k); Spacer(); Text(Units.clock(run.best[k] ?? 0)).fontWeight(.semibold).monospacedDigit() }.font(.u(13.4)) }
        }
    }
}

/// Picking the muscles that worked, on the figure itself.
struct MuscleSheet: View {
    let run: Run
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var on: [String] = []
    @State private var leaving = false
    @State private var failed = false
    private func flip(_ m: String) { withAnimation(.easeOut(duration: 0.18)) { if on.contains(m) { on.removeAll { $0 == m } } else { on.append(m) } } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18 * U) {
                    Figure(muscles: on).size(235, 320)
                        .onTapGesture { p in if let m = Figure.muscle(at: p, in: CGSize(width: 235 * U, height: 320 * U)) { flip(m) } }
                        .wide(.center).pad(.vertical, 8).background(LinearGradient(colors: [Color(hex: 0x0B0B0B), Color(hex: 0x262626)], startPoint: .top, endPoint: .bottom))
                    Text("Tap a muscle on the body, or its name").font(.u(12.4)).foregroundStyle(Color.soft)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10 * U) {
                        ForEach(Figure.all, id: \.self) { m in
                            Button(m.capitalized) { flip(m) }
                                .buttonStyle(Pill(look: on.contains(m) ? .fill : .outline, height: 42, size: 14)).accessibilityAddTraits(on.contains(m) ? .isSelected : [])
                        }
                    }
                    .pad(.horizontal, 16).sensoryFeedback(.selection, trigger: on)
                }
            }
            .background(Color.page).foregroundStyle(.white).navigationTitle("Muscles Worked").navigationBarTitleDisplayMode(.inline)
            .once { on = run.muscles }.interactiveDismissDisabled(Set(on) != Set(run.muscles))
            .alert("Discard your changes?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Editing", role: .cancel) {} }
            .alert("Could not save. Try again.", isPresented: $failed) {}
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if Set(on) != Set(run.muscles) { leaving = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { let list = Figure.all.filter(on.contains); Task { if await log.edit(run.id, ["mus": list.isEmpty ? NSNull() as Any : list as Any]) { dismiss() } else { failed = true } } } }
            }
        }
    }
}

private struct EditSheet: View {
    let run: Run
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var title = ""
    @State private var notes = ""
    @State private var beats = ""
    @State private var climb = ""
    @State private var wasBeats = ""
    @State private var wasClimb = ""
    @State private var problem = ""
    private var typed: Bool { run.from == "Typed in" }
    private var far: Bool { !["strength", "soccer", "other"].contains(run.kind) }
    private var feet: Double { Units.metric ? 1 : 0.3048 }
    @State private var failed = false
    @State private var leaving = false
    @State private var busy = false
    @State private var ready = false
    private var changed: Bool { ready && (title != run.title || notes != run.notes || beats != wasBeats || climb != wasClimb) }
    private func save() {
        var o: [String: Any] = ["title": title.trimmingCharacters(in: .whitespacesAndNewlines), "notes": notes]
        if beats != wasBeats {
            let b = beats.isEmpty ? 0 : number(beats) ?? -1
            guard b == 0 || (35...230).contains(b) else { problem = "Check the heart rate."; return }
            o["hr"] = b > 0 ? Int(b) as Any : NSNull() as Any
        }
        if climb != wasClimb {
            let c = climb.isEmpty ? 0 : number(climb) ?? -1
            guard (0...60000).contains(c) else { problem = "Check the elevation gain."; return }
            o["elev"] = c > 0 ? (c * feet * 100).rounded() / 100 as Any : NSNull() as Any
        }
        let change = o
        problem = ""; busy = true
        Task { defer { busy = false }; if await log.edit(run.id, change) { dismiss() } else { failed = true } }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField(run.name, text: $title) }
                Section("Notes") { TextField("How did it go?", text: $notes, axis: .vertical).lineLimit(4...12) }
                if typed { Section("Numbers") { Field(name: "Average heart rate", text: $beats, unit: "bpm"); if far { Field(name: "Elevation gain", text: $climb, unit: Units.metric ? "m" : "ft") } } }
                if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
            }
            .navigationTitle("Edit Activity").navigationBarTitleDisplayMode(.inline)
            .onAppear { if !ready { title = run.title; notes = run.notes; beats = plain(run.hr ?? 0, 0); climb = plain((run.elev ?? 0) / feet, 0); wasBeats = beats; wasClimb = climb; ready = true } }
            .interactiveDismissDisabled(changed || busy)
            .alert("Discard your changes?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Writing", role: .cancel) {} }
            .alert("Could not save. Try again.", isPresented: $failed) {}
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if changed { leaving = true } else { dismiss() } }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(busy)
                }
            }
        }
    }
}
