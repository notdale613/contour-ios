import Charts
import MapKit
import SwiftUI

struct ActivityView: View {
    let id: String
    @EnvironmentObject private var log: Log
    @State private var track: Track?
    @State private var editing = false
    @State private var more = false
    @Environment(\.dismiss) private var dismiss
    private var run: Run? { log.runs.first { $0.id == id } }

    var body: some View {
        Group {
            if let run { page(run) } else { ContentUnavailableView("This activity was deleted", systemImage: "trash") }
        }
        .background(Color.black)
        .navigationTitle(run?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: run) { track = await log.track(id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Edit name and notes", systemImage: "pencil") { editing = true }
                    Button("Trim, photos, shoes and more", systemImage: "slider.horizontal.3") { more = true }
                }
            }
        }
        .sheet(isPresented: $editing) { if let run { EditSheet(run: run) } }
        .fullScreenCover(isPresented: $more) { WebEditor(hash: "run-" + id) }
    }

    private func page(_ r: Run) -> some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if !r.line.isEmpty { RouteMap(run: r) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.name).font(.title.weight(.bold))
                    Text(r.when).font(.subheadline).foregroundStyle(.secondary)
                    if !r.notes.isEmpty { Text(r.notes).padding(.top, 6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Numbers(run: r)
                if let track { TrackCharts(run: r, track: track) }
                if let track, r.dist > 0 { SplitCard(run: r, splits: track.splits(Units.length)) }
                if let laps = track?.laps, laps.count > 1 { LapCard(run: r, laps: laps) }
                if !r.beats.isEmpty { ZoneCard(run: r, limits: log.settings.zones) }
                if !r.best.isEmpty { BestCard(run: r) }
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
    }
}

private struct RouteMap: View {
    let run: Run
    @State private var full = false
    var body: some View {
        map(false).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay { Button { full = true } label: { Color.clear.contentShape(Rectangle()) }.accessibilityLabel("Open the map") }
            .fullScreenCover(isPresented: $full) {
                NavigationStack { map(true).ignoresSafeArea(edges: .bottom).navigationTitle(run.name).navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { full = false } } } }
            }
    }
    private func map(_ move: Bool) -> some View {
        let p = run.path
        return Map(interactionModes: move ? .all : []) {
            MapPolyline(coordinates: p).stroke(Color.contour, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            if let a = p.first { Annotation("Start", coordinate: a) { Circle().fill(.green).stroke(.white, lineWidth: 2).frame(width: 13, height: 13) } }
            if let b = p.last { Annotation("Finish", coordinate: b) { Circle().fill(Color.contour).stroke(.white, lineWidth: 2).frame(width: 13, height: 13) } }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .annotationTitles(.hidden)
    }
}

private struct Numbers: View {
    let run: Run
    var body: some View {
        Card {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                ForEach(all, id: \.0) { Stat(name: $0.0, value: $0.1, big: true) }
            }
        }
    }
    private var all: [(String, String)] {
        var a = mainStats(run)
        func add(_ n: String, _ v: Double?, _ f: (Double) -> String) { if let v, !a.contains(where: { $0.0 == n }) { a.append((n, f(v))) } }
        add("Elevation gain", run.elev) { Units.climb($0) }
        add("Avg heart rate", run.hr) { "\(Int($0)) bpm" }
        add("Max heart rate", run.max) { "\(Int($0)) bpm" }
        add("Calories", run.cal) { "\(Int($0)) Cal" }
        add("Avg power", run.pow) { "\(Int($0)) W" }
        add("Cadence", run.cad) { "\(Int($0)) spm" }
        add("Steps", run.steps) { Int($0).formatted() }
        add("Temperature", run.temp) { Units.metric ? "\(Int($0.rounded())) °C" : "\(Int(($0 * 9 / 5 + 32).rounded())) °F" }
        return a
    }
}

private struct TrackCharts: View {
    let run: Run, track: Track
    @State private var byTime = false
    struct Dot: Identifiable { let id: Int; let x, y, hill: Double }

    var body: some View {
        let far = track.metres, hasFar = (far?.last ?? 0) > 100
        Card {
            HStack {
                Text("Charts").font(.headline)
                Spacer()
                if hasFar {
                    Picker("Along", selection: $byTime) { Text("Distance").tag(false); Text("Time").tag(true) }.pickerStyle(.segmented).fixedSize()
                }
            }
            let time = byTime || !hasFar
            if hasFar, let far { chart(run.onFoot ? "Pace" : "Speed", speeds(far), .paceBlue, time, base: nil) { run.onFoot ? Units.pace(1, $0) : Units.speed(1, $0) } }
            if let h = track.h, h.contains(where: { ($0 ?? 0) > 0 }) { chart("Heart rate", h.map { ($0 ?? 0) > 0 ? $0 : nil }, .heartRed, time, base: nil) { "\(Int($0)) bpm" } }
            if let e = track.e { chart("Elevation", e, .hillTan, time, base: nil) { Units.climb($0) } }
            if let w = track.w, w.contains(where: { ($0 ?? 0) > 0 }) { chart("Power", w, .purple, time, base: 0) { "\(Int($0)) W" } }
        }
    }

    /// Metres per second over the surrounding half minute.
    private func speeds(_ d: [Double]) -> [Double?] {
        let t = track.seconds; guard t.count == d.count else { return [] }
        var a = 0, b = 0
        return t.indices.map { i in
            while t[i] - t[a] > 15 { a += 1 }
            while b < t.count - 1, t[b] - t[i] < 15 { b += 1 }
            let s = t[b] - t[a], v = s > 0 ? (d[b] - d[a]) / s : 0
            return v > 0.4 ? v : nil
        }
    }

    private func chart(_ name: String, _ v: [Double?], _ color: Color, _ time: Bool, base: Double?, text: @escaping (Double) -> String) -> some View {
        let xs = time ? track.seconds.map { $0 / 60 } : (track.metres ?? []).map { $0 / Units.length }
        let real = v.compactMap { $0 }, sorted = real.sorted()
        let lo = base ?? (sorted.isEmpty ? 0 : sorted[sorted.count / 50]), hi = sorted.isEmpty ? 1 : sorted[sorted.count - 1 - sorted.count / 100], room = max((hi - lo) * 0.12, 0.05)
        let hills = (track.e ?? []).compactMap { $0 }, low = hills.min() ?? 0, rise = max((hills.max() ?? 0) - low, 15), step = max(1, v.count / 220)
        let dots: [Dot] = xs.count != v.count ? [] : stride(from: 0, to: v.count, by: step).compactMap { i in
            guard let y = v[i] else { return nil }
            let h = track.e.flatMap { $0.count == v.count ? $0[i] : nil } ?? low
            return Dot(id: i, x: xs[i], y: min(max(y, lo - room), hi + room), hill: lo - room + (h - low) / rise * (hi - lo) * 0.45)
        }
        return OneChart(name: name, dots: dots, color: color, range: (lo - room)...(hi + room), hills: name != "Elevation" && !hills.isEmpty, unit: time ? "min" : Units.short, average: real.isEmpty ? "" : "Avg " + text(real.reduce(0, +) / Double(real.count)), text: text)
    }

    struct OneChart: View {
        let name: String, dots: [Dot], color: Color, range: ClosedRange<Double>, hills: Bool, unit: String, average: String, text: (Double) -> String
        @State private var at: Double?
        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(name).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(touched.map { text($0.y) + "  at " + $0.x.formatted(.number.precision(.fractionLength(unit == "min" ? 0 : 2))) + " " + unit } ?? (name == "Elevation" ? "" : average)).font(.subheadline).foregroundStyle(touched == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(color)).monospacedDigit()
                }
                Chart {
                    if hills { ForEach(dots) { AreaMark(x: .value("x", $0.x), yStart: .value("base", range.lowerBound), yEnd: .value("Hills", $0.hill), series: .value("s", "hills")).foregroundStyle(Color.gray.opacity(0.35)) } }
                    ForEach(dots) { AreaMark(x: .value("x", $0.x), yStart: .value("base", range.lowerBound), yEnd: .value(name, $0.y), series: .value("s", "area")).foregroundStyle(LinearGradient(colors: [color.opacity(0.55), color.opacity(0.05)], startPoint: .top, endPoint: .bottom)) }
                    ForEach(dots) { LineMark(x: .value("x", $0.x), y: .value(name, $0.y), series: .value("s", "line")).foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round)) }
                    if let touched { RuleMark(x: .value("x", touched.x)).foregroundStyle(.white.opacity(0.6)) }
                }
                .chartYScale(domain: range)
                .chartXScale(domain: 0...max(dots.last?.x ?? 1, 0.01))
                .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { if let y = v.as(Double.self) { Text(text(y)) } } } }
                .chartXSelection(value: $at)
                .frame(height: 170)
            }
            .padding(.top, 6)
        }
        private var touched: Dot? { at.flatMap { a in dots.min { abs($0.x - a) < abs($1.x - a) } } }
    }
}

private struct SplitCard: View {
    let run: Run, splits: [Track.Split]
    var body: some View {
        if splits.count > 1 {
            let pace = splits.map { $0.sec / max($0.length, 1) }, fast = pace.min() ?? 1
            Card {
                Text("Splits").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 9) {
                    GridRow { Text(Units.short); Text(run.onFoot ? "Pace" : "Time"); Color.clear.frame(height: 1); Text("Elev"); Text("HR") }.font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(splits.enumerated()), id: \.element.id) { i, s in
                        GridRow {
                            Text(s.length < Units.length * 0.98 ? (s.length / Units.length).formatted(.number.precision(.fractionLength(2))) : "\(s.id)")
                            Text(Units.clock(run.onFoot ? pace[i] * Units.length : s.sec))
                            GeometryReader { g in Capsule().fill(Color.paceBlue.gradient).frame(width: max(6, g.size.width * fast / max(pace[i], 0.001))) }.frame(height: 12)
                            Text(s.climb.map { Units.climb($0) } ?? "–")
                            Text(s.hr.map { "\(Int($0.rounded()))" } ?? "–")
                        }
                        .font(.subheadline).monospacedDigit()
                    }
                }
            }
        }
    }
}

private struct LapCard: View {
    let run: Run, laps: [Track.Lap]
    var body: some View {
        Card {
            Text("Laps").font(.headline)
            ForEach(Array(laps.enumerated()), id: \.offset) { i, l in
                HStack {
                    Text("\(i + 1)").foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
                    Stat(name: "Distance", value: Units.distance(l.dist ?? 0)); Stat(name: "Time", value: Units.clock(l.sec ?? 0))
                    if run.onFoot, let d = l.dist, d > 0 { Stat(name: "Pace", value: Units.pace(l.sec ?? 0, d)) }
                }
            }
        }
    }
}

private struct ZoneCard: View {
    let run: Run, limits: [Double]
    private let names = ["Very easy", "Easy", "Steady", "Tempo", "Hard"], colors: [Color] = [.gray, .paceBlue, .green, .contour, .heartRed]
    var body: some View {
        let z = zones, all = max(z.reduce(0, +), 1)
        Card {
            Text("Heart rate zones").font(.headline)
            ForEach(0..<5, id: \.self) { i in
                VStack(spacing: 5) {
                    HStack { Text(names[i]); Spacer(); Text(Units.clock(z[i]) + "  " + (z[i] / all).formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(.secondary).monospacedDigit() }.font(.subheadline)
                    ProgressView(value: z[i] / all).tint(colors[i])
                }
            }
        }
    }
    private var zones: [Double] {
        run.beats.enumerated().reduce(into: [0, 0, 0, 0, 0]) { a, b in a[limits.filter { Double(run.beatFrom + b.offset) >= $0 }.count.clamped(4)] += b.element }
    }
}
private extension Int { func clamped(_ top: Int) -> Int { Swift.min(self, top) } }

let bestOrder = ["400 m", "Half mile", "1 km", "1 mile", "2 mile", "5 km", "10 km", "15 km", "10 mile", "20 km", "Half marathon", "30 km", "Marathon", "50 km"]
func bestSort(_ a: String, _ b: String) -> Bool { (bestOrder.firstIndex(of: a) ?? 99, a) < (bestOrder.firstIndex(of: b) ?? 99, b) }

private struct BestCard: View {
    let run: Run
    var body: some View {
        Card {
            Text("Best efforts").font(.headline)
            ForEach(run.best.keys.sorted(by: bestSort), id: \.self) { k in LabeledContent(k, value: Units.clock(run.best[k] ?? 0)).monospacedDigit() }
        }
    }
}

private struct EditSheet: View {
    let run: Run
    @EnvironmentObject private var log: Log
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var notes = ""
    @State private var failed = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField(run.name, text: $title) }
                Section("Notes") { TextField("How did it go?", text: $notes, axis: .vertical).lineLimit(4...12) }
            }
            .navigationTitle("Edit activity").navigationBarTitleDisplayMode(.inline)
            .onAppear { title = run.title; notes = run.notes }
            .alert("Could not save. Try again.", isPresented: $failed) {}
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { if await log.edit(run.id, ["title": title.trimmingCharacters(in: .whitespacesAndNewlines), "notes": notes]) { dismiss() } else { failed = true } } }
                }
            }
        }
    }
}
