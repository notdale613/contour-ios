import Charts
import SwiftUI

struct YouView: View {
    @EnvironmentObject private var log: Log
    @State private var part = 0
    @State private var search = ""
    @State private var kind = ""

    var body: some View {
        NavigationStack {
            List {
                Picker("Show", selection: $part) { Text("Progress").tag(0); Text("Activities").tag(1) }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                if part == 0 { ProgressPart() } else { Section { ActivityList(search: $search, kind: $kind) } }
            }
            .modifier(Searchable(on: part == 1, text: $search))
            .navigationTitle("You")
            .navigationDestination(for: Run.self) { ActivityView(id: $0.id) }
            .toolbar {
                if part == 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("Filter", systemImage: kind.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill") {
                            Picker("Kind", selection: $kind) { Text("Everything").tag(""); Text("Runs").tag("run"); Text("Walks").tag("walk"); Text("Hikes").tag("hike"); Text("Rides").tag("ride"); Text("Swims").tag("swim"); Text("Weight training").tag("strength") }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape.fill") } }
            }
        }
    }
}

private struct Searchable: ViewModifier {
    let on: Bool
    @Binding var text: String
    func body(content: Content) -> some View {
        if on { content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your activities") } else { content }
    }
}

private struct ProgressPart: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        Section {
            HStack(spacing: 14) {
                Text(String(log.settings.name.prefix(1)).uppercased()).font(.title.weight(.bold)).frame(width: 60, height: 60).background(Color.contour.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(log.settings.name.isEmpty ? "Your training" : log.settings.name).font(.title2.weight(.bold))
                    Label("\(log.streak) week streak", systemImage: "flame.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.contour)
                }
            }
        }
        Section { WeeksChart() }
        Section("This year") {
            let y = log.sum(Calendar.current.dateInterval(of: .year, for: .now)?.start ?? .now)
            LabeledContent("Runs", value: "\(y.n)"); LabeledContent("Distance", value: Units.distance(y.dist, 1)); LabeledContent("Time", value: Units.hours(y.sec)); LabeledContent("Elevation gain", value: Units.climb(y.climb))
        }
        Section("More") {
            NavigationLink { StatsView() } label: { Label("Statistics", systemImage: "chart.bar.fill") }
            NavigationLink { HealthView() } label: { Label("Health", systemImage: "heart.fill") }
            NavigationLink { PlanView() } label: { Label("Training plan", systemImage: "calendar") }
            NavigationLink { WebPage(hash: "gallery", title: "Gallery") } label: { Label("Gallery", systemImage: "photo.fill.on.rectangle.fill") }
        }
    }
}

private struct WeeksChart: View {
    @EnvironmentObject private var log: Log
    @State private var kind = "run"
    @State private var at: Date?
    var body: some View {
        let w = log.weeks(12, kind), pick = w.last { $0.id <= (at ?? .now) } ?? w[w.count - 1]
        VStack(alignment: .leading, spacing: 14) {
            Picker("Kind", selection: $kind) { Text("Run").tag("run"); Text("Walk").tag("walk"); Text("Ride").tag("ride") }.pickerStyle(.segmented)
            Text(at == nil ? "This week" : span(pick.id)).font(.headline)
            HStack { Stat(name: "Distance", value: Units.distance(pick.sum.dist), big: true); Stat(name: "Time", value: Units.hours(pick.sum.sec), big: true); Stat(name: "Elev gain", value: Units.climb(pick.sum.climb), big: true) }
            Text("Past 12 weeks").font(.subheadline).foregroundStyle(.secondary)
            Chart(w) { x in
                area(x)
                line(x)
                dot(x, x.id == pick.id)
            }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { label(v) } } }
            .chartXAxis { AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
            .chartXSelection(value: $at)
            .frame(height: 180)
        }
        .padding(.vertical, 6)
    }

    private func span(_ a: Date) -> String {
        let f = Date.FormatStyle.dateTime.month().day()
        return a.formatted(f) + " to " + Day.add(a, 6).formatted(f)
    }
    @ViewBuilder private func label(_ v: AxisValue) -> some View { if let y = v.as(Double.self) { Text("\(Int(y)) \(Units.short)") } }
    private func far(_ x: Log.Week) -> Double { x.sum.dist / Units.length }
    private func area(_ x: Log.Week) -> some ChartContent {
        let fade = LinearGradient(colors: [Color.contour.opacity(0.5), Color.clear], startPoint: .top, endPoint: .bottom)
        return AreaMark(x: .value("Week", x.id), y: .value("Distance", far(x))).foregroundStyle(fade)
    }
    private func line(_ x: Log.Week) -> some ChartContent {
        LineMark(x: .value("Week", x.id), y: .value("Distance", far(x))).foregroundStyle(Color.contour).lineStyle(StrokeStyle(lineWidth: 2.5))
    }
    private func dot(_ x: Log.Week, _ on: Bool) -> some ChartContent {
        PointMark(x: .value("Week", x.id), y: .value("Distance", far(x))).foregroundStyle(Color.contour).symbolSize(on ? 110 : 34)
    }
}

struct StatsView: View {
    @EnvironmentObject private var log: Log
    @State private var kind = "run"
    var body: some View {
        List {
            Picker("Kind", selection: $kind) { Text("Run").tag("run"); Text("Walk").tag("walk"); Text("Ride").tag("ride"); Text("Swim").tag("swim") }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section("Last 4 weeks, each week") {
                let s = log.sum(Day.add(.now, -28), .distantFuture, kind)
                LabeledContent("Activities", value: (Double(s.n) / 4).formatted(.number.precision(.fractionLength(0...1)))); LabeledContent("Distance", value: Units.distance(s.dist / 4, 1)); LabeledContent("Time", value: Units.hours(s.sec / 4))
            }
            Section("This year") { rows(log.sum(Calendar.current.dateInterval(of: .year, for: .now)?.start ?? .now, .distantFuture, kind)) }
            Section("All time") { rows(log.sum(.distantPast, .distantFuture, kind)) }
            if kind == "run", !bests.isEmpty {
                Section("Personal records") {
                    ForEach(bests, id: \.name) { b in NavigationLink(value: b.run) { LabeledContent { Text(Units.clock(b.sec)).monospacedDigit() } label: { Text(b.name); Text(b.run.date.formatted(date: .abbreviated, time: .omitted)) } } }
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
            if log.health.isEmpty { ContentUnavailableView("No health numbers yet", systemImage: "heart", description: Text("Sleep, resting heart rate and fitness come from Apple Health.")) }
            one("Sleep", \.sleep, .indigo) { "\(Int($0))h \(Int(($0 * 60).rounded()) % 60)m" }
            one("Resting heart rate", \.rhr, .heartRed) { "\(Int($0)) bpm" }
            one("Heart rate variability", \.hrv, .teal) { "\(Int($0)) ms" }
            one("Cardio fitness (VO₂ max)", \.vo2, .contour) { $0.formatted(.number.precision(.fractionLength(1))) }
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
    var body: some View {
        let next = log.plan.filter { $0.day >= Day.text(.now) }
        List {
            if next.isEmpty { ContentUnavailableView("Nothing planned", systemImage: "calendar", description: Text("Make a plan with Change plan.")) }
            ForEach(next) { p in
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.date.formatted(.dateTime.weekday(.wide).month().day())).font(.caption).foregroundStyle(Color.contour)
                    HStack { Text(p.title).font(.headline); Spacer(); if p.dist > 0 { Text(Units.distance(p.dist, 1)).foregroundStyle(.secondary) } }
                    if !p.note.isEmpty { Text(p.note).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("Training plan").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink("Change plan") { WebPage(hash: "workouts", title: "Training plan") } } }
    }
}
