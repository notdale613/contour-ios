import MapKit
import SwiftUI

/// A number with its name below or above it.
struct Stat: View {
    let name: String, value: String
    var big = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(value).font(big ? .title2.weight(.bold) : .headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The three numbers that fit each kind of activity.
@MainActor
func mainStats(_ r: Run) -> [(String, String)] {
    var a: [(String, String)] = []
    if r.dist > 0 { a.append(("Distance", Units.distance(r.dist))) }
    if r.dist > 0, r.onFoot { a.append(("Pace", Units.pace(r.sec, r.dist))) } else if r.dist > 0 { a.append(("Speed", Units.speed(r.sec, r.dist))) }
    a.append(("Time", Units.clock(r.sec)))
    if r.dist == 0 {
        if let h = r.hr { a.append(("Avg heart rate", "\(Int(h)) bpm")) }
        if let c = r.cal { a.append(("Calories", "\(Int(c)) Cal")) }
    }
    return a
}

struct StatRow: View {
    let run: Run
    var body: some View {
        HStack { ForEach(mainStats(run), id: \.0) { Stat(name: $0.0, value: $0.1) } }
    }
}

/// A still picture of the route on Apple's map. Kept in memory, so scrolling stays smooth.
struct RoutePicture: View {
    let run: Run
    @State private var image: UIImage?
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; return c }()

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(.tertiarySystemBackground)
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .task(id: run.line) { await draw(g.size) }
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityLabel("Map of the route")
    }

    private func draw(_ size: CGSize) async {
        let path = run.path, key = "\(run.id) \(run.line.count) \(Int(size.width))" as NSString
        guard path.count > 1, size.width > 10 else { return }
        if let have = Self.cache.object(forKey: key) { image = have; return }
        let o = MKMapSnapshotter.Options()
        let line = MKPolyline(coordinates: path, count: path.count), b = line.boundingMapRect
        let pad = max(b.width, b.height, 800) * 0.2
        o.mapRect = b.insetBy(dx: -pad, dy: -pad); o.size = size
        o.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        o.pointOfInterestFilter = .excludingAll
        guard let shot = try? await MKMapSnapshotter(options: o).start(), !Task.isCancelled else { return }
        let made = UIGraphicsImageRenderer(size: size).image { _ in
            shot.image.draw(at: .zero)
            let p = UIBezierPath()
            for (i, c) in path.enumerated() { let q = shot.point(for: c); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
            p.lineWidth = 4; p.lineCapStyle = .round; p.lineJoinStyle = .round
            UIColor(Color.contour).setStroke(); p.stroke()
        }
        Self.cache.setObject(made, forKey: key); image = made
    }
}

struct RunRow: View {
    let run: Run
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: run.symbol).font(.title3).foregroundStyle(Color.contour).frame(width: 40, height: 40).background(Color.contour.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(run.name).font(.headline).lineLimit(1)
                Text(line).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                Text(run.when).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
    private var line: String { mainStats(run).map(\.1).joined(separator: "  ·  ") }
}
