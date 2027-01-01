import SwiftUI
import UIKit

/// The curves under an activity. They are worked out once, away from the screen, and drawn as one picture each,
/// so scrolling past them costs nothing.
struct Trace: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case pace, heart, hill, power }
    let kind: Kind
    /// Up to 300 values with the place of each between 0 and 1.
    let y: [Double?], far: [Double], time: [Double], hills: [Double]
    let low, high, average, top: Double
    var id: String { kind.rawValue }
}

struct Traces: Sendable {
    let list: [Trace], splits: [Track.Split]
    let metres, seconds: Double
    var hasFar: Bool { metres > 100 }

    static func make(_ track: Track, split: Double) -> Traces {
        let t = track.seconds, n = t.count, d = (track.metres ?? []).count == n ? track.metres ?? [] : [], long = d.last ?? 0, end = t.last ?? 0
        guard n > 2, end > 0 else { return Traces(list: [], splits: [], metres: 0, seconds: 0) }
        let bins = min(300, n)
        // Averages of equal slices, so no peak is left out by chance.
        func thin(_ v: [Double?]) -> [Double?] {
            (0..<bins).map { b in let a = v[(b * n / bins)..<max(b * n / bins + 1, (b + 1) * n / bins)].compactMap { $0 }; return a.isEmpty ? nil : a.reduce(0, +) / Double(a.count) }
        }
        // Whole beats would draw a staircase: every point leans a little on its neighbours. The numbers beside the curve stay exact.
        func soft(_ v: [Double?]) -> [Double?] {
            v.indices.map { i in
                guard let m = v[i] else { return nil }
                var sum = m * 3, parts = 3.0
                for (o, w) in [(-2, 1.0), (-1, 2.0), (1, 2.0), (2, 1.0)] where v.indices.contains(i + o) { if let x = v[i + o] { sum += x * w; parts += w } }
                return sum / parts
            }
        }
        let time = thin(t.map { $0 / end }).map { $0 ?? 0 }, far = long > 100 ? thin(d.map { min(1, max(0, $0 / long)) }).map { $0 ?? 0 } : []
        let rise = (track.e ?? []).count == n ? thin(track.e ?? []) : [], real = rise.compactMap { $0 }, floor = real.min() ?? 0, span = max((real.max() ?? 0) - floor, 15)
        let hills = real.isEmpty ? [] : rise.map { (($0 ?? floor) - floor) / span }
        var list: [Trace] = []
        func add(_ kind: Trace.Kind, _ v: [Double?], hill: Bool = true, zero: Bool = false) {
            let all = v.compactMap { $0 }.sorted(); guard v.count == n, all.count > 2 else { return }
            let lo = zero ? 0 : all[all.count / 50], hi = all[all.count - 1 - all.count / 100], room = max((hi - lo) * 0.12, 0.05)
            list.append(Trace(kind: kind, y: kind == .heart ? soft(thin(v)) : thin(v), far: far, time: time, hills: hill ? hills : [], low: zero ? 0 : lo - room, high: hi + room, average: all.reduce(0, +) / Double(all.count), top: all[all.count - 1]))
        }
        if long > 100 { add(.pace, speeds(t, d)) }
        add(.heart, (track.h ?? []).map { ($0 ?? 0) > 0 ? $0 : nil })
        add(.hill, track.e ?? [], hill: false)
        if (track.w ?? []).contains(where: { ($0 ?? 0) > 0 }) { add(.power, track.w ?? [], zero: true) }
        return Traces(list: list, splits: long > 0 ? track.splits(split) : [], metres: long, seconds: end)
    }

    /// Metres per second over the surrounding half minute.
    private static func speeds(_ t: [Double], _ d: [Double]) -> [Double?] {
        var a = 0, b = 0
        return t.indices.map { i in
            while t[i] - t[a] > 15 { a += 1 }
            while b < t.count - 1, t[b] - t[i] < 15 { b += 1 }
            let s = t[b] - t[a], v = s > 0 ? (d[b] - d[a]) / s : 0
            return v > 0.4 ? v : nil
        }
    }
}

struct TraceCard: View {
    let trace: Trace, run: Run, byTime: Bool, metres: Double, seconds: Double
    @State private var at: CGFloat?

    var body: some View {
        let x = byTime || trace.far.isEmpty ? trace.time : trace.far
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) { Text(name).font(.u(16.8, .bold)); Spacer(); Text(reading(x)).font(.u(12.6, .semibold)).foregroundStyle(at == nil ? Color.dim : color).monospacedDigit() }.frame(height: 24 * U)
            TraceDrawing(trace: trace, x: x, color: color, ticks: [trace.high, (trace.high + trace.low) / 2, trace.low].map(short), ends: byTime || trace.far.isEmpty ? ["0:00", Units.clock(seconds / 2), Units.clock(seconds)] : ["0", Units.far(metres / 2), Units.far(metres)])
                .equatable()
                .overlay(alignment: .topLeading) { GeometryReader { g in if let at { Rectangle().fill(.white).frame(width: 1.5, height: g.size.height - 20 * U).offset(x: at * (g.size.width - TraceDrawing.side)) } } }
                .overlay { SidewaysTouch { p, w in at = p.map { min(1, max(0, $0 / (w - TraceDrawing.side))) } } }
                .frame(height: 150 * U).pad(.top, 12)
            ForEach(rows, id: \.0) { r in HStack { Text(r.0); Spacer(); Text(r.1).fontWeight(.semibold) }.font(.u(13.4)).frame(height: 40 * U).overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0x2A2A28)).frame(height: 0.5) } }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(rows.map { $0.0 + " " + $0.1 }.joined(separator: ", "))
    }

    private var name: String { switch trace.kind { case .pace: run.onFoot ? "Pace" : "Speed"; case .heart: "Heart Rate"; case .hill: "Elevation"; case .power: "Power" } }
    private var color: Color { switch trace.kind { case .pace: Color(hex: 0x5B8FD6); case .heart: Color(hex: 0xD5475C); case .hill: Color(hex: 0xA8A39A); case .power: Color(hex: 0x9A5BD6) } }
    private func short(_ v: Double) -> String {
        switch trace.kind {
        case .pace: run.onFoot ? Units.clock(Units.length / max(v, 0.3)) : (v * 3600 / Units.length).formatted(.number.precision(.fractionLength(0)))
        case .hill: Units.climb(v)
        default: "\(Int(v.rounded()))"
        }
    }
    private func full(_ v: Double) -> String {
        switch trace.kind {
        case .pace: run.onFoot ? Units.pace(1, v) : Units.speed(1, v)
        case .heart: "\(Int(v.rounded())) bpm"
        case .hill: Units.climb(v)
        case .power: "\(Int(v.rounded())) W"
        }
    }
    private var rows: [(String, String)] {
        switch trace.kind {
        case .pace: [(run.onFoot ? "Avg Pace" : "Avg Speed", full(run.sec > 0 && run.dist > 0 ? run.dist / run.sec : trace.average))]
        case .heart: [("Avg Heart Rate", full(run.hr ?? trace.average)), ("Max Heart Rate", full(run.max ?? trace.top))]
        case .hill: (run.elev.map { [("Elevation Gain", Units.climb($0))] } ?? []) + [("Max Elevation", full(trace.top))]
        case .power: [("Avg Power", full(run.pow ?? trace.average)), ("Max Power", full(trace.top))]
        }
    }
    private func reading(_ x: [Double]) -> String {
        guard let at, let i = x.indices.min(by: { abs(x[$0] - Double(at)) < abs(x[$1] - Double(at)) }) else { return "" }
        let place = byTime || trace.far.isEmpty ? Units.clock(Double(at) * seconds) : Units.distance(Double(at) * metres)
        return (trace.y[i].map(full) ?? "–") + "  ·  " + place
    }
}

private struct TraceDrawing: View, Equatable {
    static let side = 52 * U
    let trace: Trace, x: [Double], color: Color, ticks: [String], ends: [String]
    nonisolated static func == (a: Self, b: Self) -> Bool { a.trace == b.trace && a.ends == b.ends && a.ticks == b.ticks }
    var body: some View {
        Canvas { c, size in
            let w = size.width - Self.side, h = size.height - 20 * U, k = max(trace.high - trace.low, 0.001)
            func label(_ s: String) -> GraphicsContext.ResolvedText { c.resolve(Text(s).font(.u(10.4)).foregroundStyle(Color.dim)) }
            for i in 0..<3 {
                let y = h * CGFloat(i) / 2
                c.fill(Path(CGRect(x: 0, y: y, width: w, height: 0.6)), with: .color(Color(hex: 0x323230)))
                c.draw(label(ticks[i]), at: CGPoint(x: size.width, y: min(max(y, 6 * U), h - 4 * U)), anchor: .trailing)
                c.draw(label(ends[i]), at: CGPoint(x: w * CGFloat(i) / 2, y: h + 12 * U), anchor: i == 0 ? .leading : i == 1 ? .center : .trailing)
            }
            if trace.hills.count == x.count {
                var p = Path(); p.move(to: CGPoint(x: 0, y: h))
                for i in x.indices { p.addLine(to: CGPoint(x: w * CGFloat(x[i]), y: h - h * 0.45 * CGFloat(trace.hills[i]))) }
                p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath(); c.fill(p, with: .color(.white.opacity(0.1)))
            }
            var line = Path(), area = Path(), first: CGPoint?, last = CGPoint.zero
            func close() { if let a = first { area.addLine(to: CGPoint(x: last.x, y: h)); area.addLine(to: CGPoint(x: a.x, y: h)); area.closeSubpath() }; first = nil }
            for i in x.indices {
                guard let v = trace.y[i] else { close(); continue }
                let part = CGFloat((v - trace.low) / k), y = h - h * part, p = CGPoint(x: w * CGFloat(x[i]), y: min(h, max(0, y)))
                if first == nil { first = p; line.move(to: p); area.move(to: p) } else { line.addLine(to: p); area.addLine(to: p) }
                last = p
            }
            close()
            c.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.85), color.opacity(0.45)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        }
    }
}

/// Reads a finger that moves sideways or holds still. A finger that moves up or down always scrolls the page.
private struct SidewaysTouch: UIViewRepresentable {
    let moved: (CGFloat?, CGFloat) -> Void
    func makeCoordinator() -> Owner { Owner(moved) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(), pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Owner.go)), hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Owner.go))
        hold.minimumPressDuration = 0.25; pan.delegate = context.coordinator; hold.delegate = context.coordinator
        v.addGestureRecognizer(pan); v.addGestureRecognizer(hold); return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.moved = moved }

    @MainActor final class Owner: NSObject, UIGestureRecognizerDelegate {
        var moved: (CGFloat?, CGFloat) -> Void
        init(_ f: @escaping (CGFloat?, CGFloat) -> Void) { moved = f }
        @objc func go(_ g: UIGestureRecognizer) {
            guard let v = g.view else { return }
            switch g.state { case .began, .changed: moved(g.location(in: v).x, v.bounds.width); default: moved(nil, v.bounds.width) }
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let s = p.velocity(in: p.view); return abs(s.x) > abs(s.y) * 1.3
        }
        /// Swiping back from the edge of the screen still works; elsewhere the curve comes first.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            g is UIPanGestureRecognizer && other is UIPanGestureRecognizer && !(other is UIScreenEdgePanGestureRecognizer) && !(other.view is UIScrollView)
        }
    }
}
