import Charts
import SwiftUI

/// The pages behind the cards on Home and You.
struct DetailView: View {
    let what: String
    @EnvironmentObject private var log: Log
    @State private var length = "5K"
    @State private var chosen: Event?
    @State private var editing: Event?
    @State private var adding = false
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14 * U) { content }.foregroundStyle(.white).padding(16 * U)
        }
        .background(.black).bar(title)
        .sheet(item: $chosen) { e in EventSheet(event: e, edit: { chosen = nil; Task { try? await Task.sleep(for: .seconds(0.5)); editing = e } }, dismiss: { chosen = nil }).presentationDetents([.medium]) }
        .sheet(item: $editing) { EventForm(was: $0) { editing = nil } }
        .sheet(isPresented: $adding) { EventForm(was: nil) { adding = false } }
    }
    private var title: String { ["race": "Performance Predictions", "streak": "Streak", "weeks": "Your Progress", "best": "Best Efforts", "effort": "Relative Effort", "log": "Training Log", "month": "Month In Sport", "trophies": "Trophy Case", "events-local": "Local Events", "events-race": "Races"][what] ?? "" }

    @ViewBuilder private var content: some View {
        switch what {
        case "race": race
        case "streak": StreakTile(opens: false); months
        case "weeks": weeks
        case "best": best
        case "effort": effort
        case "log": logs
        case "month": monthly
        case "trophies": trophies
        case "events-local", "events-race": events
        default: EmptyView()
        }
    }
    private func line(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).fontWeight(.semibold).monospacedDigit() }.font(.u(13.8)).frame(height: 38 * U) }

    @ViewBuilder private var race: some View {
        if let d = log.raceDays {
            Tile { Heading(log.raceName); Text(d == 0 ? "Race day" : d == 1 ? "1 day to go" : "\(d) days to go").font(.u(26, .bold)).pad(.top, 8); Text(Day.date(log.settings.race).formatted(date: .complete, time: .omitted)).font(.u(12.6)).foregroundStyle(Color.soft)
                if log.settings.goal > 0 { line("Your goal", Units.clock(log.settings.goal)).pad(.top, 8) }
                if let p = log.predict(log.settings.raceDist) { line("Likely time today", Units.clock(p)) } }
        }
        Tile {
            Heading("Likely times today")
            if log.predict(5000) == nil { Text("Run 4 km or more to see your likely race times.").font(.u(12.6)).foregroundStyle(Color.soft).pad(.top, 10) }
            ForEach([(5000.0, "e-r5k"), (10000.0, "e-r10k"), (21097.5, "e-rhalf"), (42195.0, "e-rfull")], id: \.0) { PredictionRow(m: $0.0, art: $0.1).pad(.top, 16) }
        }
        NavigationLink { RaceView() } label: { Text(log.raceDays == nil ? "Set a Race Goal" : "Change Race Goal") }.buttonStyle(Pill(look: .fill, height: 44, size: 14.6))
        Text("Worked out from your best effort of 3 km or longer in the last 120 days. The green number is how much faster that is than 30 days ago.").font(.u(11.7)).foregroundStyle(Color.dim)
    }

    @ViewBuilder private var months: some View {
        let c = Calendar.current, days = Set(log.runs.map(\.day)), first = c.dateInterval(of: .month, for: .now)!.start
        ForEach(1..<7, id: \.self) { k in
            let a = c.date(byAdding: .month, value: -k, to: first)!, n = c.range(of: .day, in: .month, for: a)!.count, on = (0..<n).filter { days.contains(Day.text(Day.add(a, $0))) }.count
            Tile { line(a.formatted(.dateTime.month(.wide).year()), on == 1 ? "1 active day" : "\(on) active days") }
        }
    }

    @ViewBuilder private var weeks: some View {
        let m = Day.monday(.now)
        ForEach(0..<26, id: \.self) { i in
            let a = Day.add(m, -7 * i), r = log.week(a), runs = r.filter { $0.kind == "run" }
            Tile {
                Heading(i == 0 ? "This week" : Day.span(a))
                HStack(spacing: 24 * U) { Num(name: "Activities", value: "\(r.count)"); Num(name: "Time", value: Units.hours(r.reduce(0) { $0 + $1.sec })); Num(name: "Run", value: Units.distance(runs.reduce(0) { $0 + $1.dist }, 1)) }.pad(.top, 10)
            }
        }
    }

    @ViewBuilder private var best: some View {
        let have = Log.lengths.map(\.name).filter { !log.efforts($0).isEmpty }
        if have.isEmpty { Empty(art: "e-gauge", title: "No best efforts yet", text: "They show up after your first run.") } else {
            let l = have.contains(length) ? length : have[0]
            ScrollView(.horizontal) { HStack(spacing: 8 * U) { ForEach(have, id: \.self) { n in Button(n) { length = n }.buttonStyle(Pill(look: n == l ? .hot : .outline, height: 32, size: 12, wide: false)) } } }.scrollIndicators(.hidden)
            Tile {
                ForEach(Array(log.efforts(l).prefix(20).enumerated()), id: \.element.id) { i, e in
                    NavigationLink(value: Stop.run(e.run.id)) {
                        HStack(spacing: 12 * U) {
                            if i < 3 { Icon(["g-medal-gold", "g-medal-silver", "g-medal-bronze"][i], 36) } else { Text("\(i + 1)").font(.u(14.6)).foregroundStyle(Color.dim).size(36) }
                            VStack(alignment: .leading, spacing: 2 * U) { Text(e.run.name).font(.u(14)).lineLimit(1); Text(Day.nice(e.run.day) + (e.exact ? "" : ", from average pace")).font(.u(10.8)).foregroundStyle(Color.soft) }
                            Spacer(); Text(Units.clock(e.sec)).font(.u(14.6)).monospacedDigit()
                        }
                        .frame(height: 56 * U).tappable()
                    }
                    .buttonStyle(Quiet())
                }
            }
        }
    }

    @ViewBuilder private var effort: some View {
        let m = Day.monday(.now), w = (0..<12).map { i -> (Date, Double) in let a = Day.add(m, -7 * i); return (a, log.week(a).reduce(0) { $0 + log.load($1) }) }, top = max(w.map(\.1).max() ?? 1, 1)
        Tile {
            ForEach(w, id: \.0) { a, v in
                HStack(spacing: 10 * U) {
                    Text(a.formatted(.dateTime.month(.abbreviated).day())).font(.u(12.4)).frame(width: 52 * U, alignment: .leading)
                    ZStack(alignment: .leading) { Color.clear; RoundedRectangle(cornerRadius: 3 * U).fill(a == m ? Color(hex: 0xD01F4B) : Color(hex: 0x7A35B8)).frame(width: pt(max(2.0, 200.0 * v / top))) }.frame(width: 200 * U, height: 16 * U)
                    Text("\(Int(v.rounded()))").font(.u(13.4, .bold)).wide(.trailing)
                }
                .frame(height: 36 * U)
            }
        }
        Text("How hard each week was, from your heart rate and how long you trained. Activities without heart rate are not counted.").font(.u(11.7)).foregroundStyle(Color.dim)
    }

    @ViewBuilder private var logs: some View {
        let m = Day.monday(.now)
        ForEach(0..<16, id: \.self) { k in
            let a = Day.add(m, -7 * k), all = log.week(a), secs = (0..<7).map { i in all.filter { $0.day == Day.text(Day.add(a, i)) }.reduce(0) { $0 + $1.sec } }
            Tile { HStack { Text(Day.span(a)); Spacer(); Text(Units.hours(secs.reduce(0, +))) }.font(.u(12)); Bubbles(secs: secs).pad(.top, 16) }
        }
    }

    @ViewBuilder private var monthly: some View {
        let c = Calendar.current, first = c.dateInterval(of: .month, for: .now)!.start
        if log.runs.isEmpty { Empty(art: "e-bars", title: "Nothing to add up yet", text: "Each month with an activity gets its own card here.") }
        ForEach(0..<12, id: \.self) { k in
            let a = c.date(byAdding: .month, value: -k, to: first)!, key = String(Day.text(a).prefix(7)), r = log.runs.filter { $0.day.hasPrefix(key) }
            if !r.isEmpty {
                Tile {
                    Text(a.formatted(.dateTime.month(.wide).year())).font(.u(19, .bold)).pad(.bottom, 6)
                    line("Activities", "\(r.count)"); line("Active days", "\(Set(r.map(\.day)).count)"); line("Time", Units.hours(r.reduce(0) { $0 + $1.sec }))
                    line("Run", Units.distance(r.filter { $0.kind == "run" }.reduce(0) { $0 + $1.dist }, 1)); line("Climb", Units.climb(r.reduce(0) { $0 + ($1.elev ?? 0) }))
                }
            }
        }
    }

    @ViewBuilder private var trophies: some View {
        let t = log.trophies
        if t.isEmpty { Empty(art: "e-t1", title: "No trophies yet", text: "Your first one comes with your first activity.") }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 3), spacing: 24 * U) {
            ForEach(t) { x in VStack(spacing: 3 * U) { TrophyView(item: x); Text(Day.nice(x.day)).font(.u(10.4)).foregroundStyle(Color.dim) } }
        }
    }

    private func card(_ e: Event) -> some View {
        Button { chosen = e } label: { Group { if e.type == "race" { RaceCard(event: e) } else { LocalCard(event: e) } }.frame(maxWidth: .infinity) }.buttonStyle(Quiet())
    }
    @ViewBuilder private var events: some View {
        let type = what == "events-race" ? "race" : "local", list = Event.coming(type, log)
        if list.isEmpty { Empty(art: "e-map", title: "Nothing coming up", text: "Add a race or a group run under Groups.") }
        let today = Day.text(.now), past = log.settings.events.filter { $0.type == type && !$0.weekly && $0.day < today }.sorted { $0.day > $1.day }
        ForEach(list) { card($0) }
        if !past.isEmpty { Text("Past").font(.u(19, .bold)).pad(.top, 10); ForEach(past) { card($0).opacity(0.7) } }
        Button("Add an Event or Race") { adding = true }.buttonStyle(Pill(look: .outline, height: 44, size: 14))
    }
}

struct StatsView: View {
    @EnvironmentObject private var log: Log
    @State private var kind = "run"
    var body: some View {
        List {
            Picker("Kind", selection: $kind) { Text("Run").tag("run"); Text("Walk").tag("walk"); Text("Ride").tag("ride"); Text("Swim").tag("swim") }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section("Last 4 weeks, each week") {
                let s = log.sum(Day.add(.now, -27), .distantFuture, kind)
                LabeledContent("Activities", value: (Double(s.n) / 4).formatted(.number.precision(.fractionLength(0...1)))); LabeledContent("Distance", value: Units.distance(s.dist / 4, 1)); LabeledContent("Time", value: Units.hours(s.sec / 4))
            }
            Section("This year") { rows(log.sum(Calendar.current.dateInterval(of: .year, for: .now)?.start ?? .now, .distantFuture, kind)) }
            Section("All time") { rows(log.sum(.distantPast, .distantFuture, kind)) }
            if kind == "run", !bests.isEmpty {
                Section("Personal records") {
                    ForEach(bests, id: \.name) { b in NavigationLink { ActivityView(id: b.run.id) } label: { LabeledContent { Text(Units.clock(b.sec)).monospacedDigit() } label: { Text(b.name); Text(b.run.date.formatted(date: .abbreviated, time: .omitted)) } } }
                }
            }
        }
        .navigationTitle("Statistics").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func rows(_ s: Log.Sum) -> some View {
        LabeledContent("Activities", value: "\(s.n)"); LabeledContent("Distance", value: Units.distance(s.dist, 1)); LabeledContent("Time", value: Units.hours(s.sec)); LabeledContent("Elevation gain", value: Units.climb(s.climb))
    }
    private var bests: [(name: String, sec: Double, run: Run)] {
        var b: [String: (Double, Run)] = [:]
        for r in log.runs where r.kind == "run" { for (n, s) in r.best where s < b[n]?.0 ?? .infinity { b[n] = (s, r) } }
        return b.keys.sorted(by: bestSort).compactMap { n in b[n].map { (n, $0.0, $0.1) } }
    }
}

struct HealthView: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        List {
            if !log.health.contains(where: { $0.id >= Day.text(Day.add(.now, -60)) && ($0.sleep != nil || $0.rhr != nil || $0.hrv != nil || $0.vo2 != nil) }) { ContentUnavailableView("No health numbers in the last 60 days", systemImage: "heart", description: Text("Sleep, resting heart rate and fitness come from Apple Health.")) }
            one("Sleep", \.sleep, .indigo) { Units.hours($0 * 3600) }
            one("Resting heart rate", \.rhr, .heartRed) { "\(Int($0)) bpm" }
            one("Heart rate variability", \.hrv, .teal) { "\(Int($0)) ms" }
            one("Cardio fitness (VO₂ max)", \.vo2, .hot) { $0.formatted(.number.precision(.fractionLength(1))) }
        }
        .navigationTitle("Health").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func one(_ name: String, _ key: KeyPath<HealthDay, Double?>, _ color: Color, _ text: @escaping (Double) -> String) -> some View {
        let from = Day.text(Day.add(.now, -60)), d = log.health.filter { $0.id >= from && $0[keyPath: key] != nil }
        if let last = d.last, let v = last[keyPath: key] {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(color)
                    HStack(alignment: .firstTextBaseline) { Text(text(v)).font(.title2.weight(.bold)); Text(last.date.formatted(.dateTime.month().day())).font(.footnote).foregroundStyle(.secondary) }
                    Chart(d) { x in
                        LineMark(x: .value("Day", x.date), y: .value(name, x[keyPath: key] ?? 0)).foregroundStyle(color)
                        PointMark(x: .value("Day", x.date), y: .value(name, x[keyPath: key] ?? 0)).foregroundStyle(color).symbolSize(16)
                    }
                    .chartYScale(domain: .automatic(includesZero: false)).frame(height: 120)
                }
                .padding(.vertical, 4)
            }
        }
    }
}

struct PlanView: View {
    @EnvironmentObject private var log: Log
    @State private var asking = false
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        let next = log.plan.filter { $0.day >= Day.text(.now) }
        List {
            if next.isEmpty { ContentUnavailableView("Nothing planned", systemImage: "calendar", description: Text("Make a plan with Change plan.")) }
            ForEach(next) { p in
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.date.formatted(.dateTime.weekday(.wide).month().day())).font(.caption).foregroundStyle(Color.hot)
                    HStack { Text(p.name).font(.headline); Spacer(); if p.dist > 0 { Text(Units.distance(p.dist, 1)).foregroundStyle(.secondary) } }
                    if !p.note.isEmpty { Text(Units.words(p.note)).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            if next.contains(where: \.auto) {
                Button("Remove This Plan", role: .destructive) { asking = true }.disabled(busy)
                    .confirmationDialog("The coming workouts of this plan go. What you added yourself and what you have done stays.", isPresented: $asking, titleVisibility: .visible) {
                        Button("Remove It", role: .destructive) { busy = true; Task { for p in next where p.auto { if !(await WebHost.shared.remove("plan/" + p.id)) { failed = true; break } }; busy = false } }
                    }
            }
        }
        .alert("Could not remove all of it. Try again.", isPresented: $failed) {}
        .navigationTitle("Training Plan").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink("Change plan") { WebPage(hash: "workouts", title: "Training plan") } } }
    }
}
