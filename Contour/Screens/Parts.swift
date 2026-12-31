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
    a.append(("Time", Units.feed(r.sec)))
    if r.dist == 0 {
        if let h = r.hr { a.append(("Avg HR", "\(Int(h)) bpm")) }
        if let c = r.cal { a.append(("Cal", "\(Int(c)) Cal")) }
    }
    return a
}

/// A still picture of the route on Apple's map. Kept in memory, so scrolling stays smooth.
struct RoutePicture: View {
    let run: Run
    var height: CGFloat = 249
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
        .frame(height: height * U)
        .clipped()
        .accessibilityLabel("Map of the route")
    }

    private func draw(_ size: CGSize) async {
        let path = run.path, key = "\(run.id) \(run.line.count) \(Int(size.width)) \(UserDefaults.standard.string(forKey: "picture") ?? "")" as NSString
        guard path.count > 1, size.width > 10 else { return }
        if let have = Self.cache.object(forKey: key) { image = have; return }
        let o = MKMapSnapshotter.Options()
        let line = MKPolyline(coordinates: path, count: path.count), b = line.boundingMapRect
        let pad = max(b.width, b.height, 800) * 0.2
        o.mapRect = b.insetBy(dx: -pad, dy: -pad); o.size = size
        if UserDefaults.standard.string(forKey: "picture") == "satellite" { o.preferredConfiguration = MKHybridMapConfiguration() }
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

/// Front and back of a body, with the muscles that worked in orange.
struct Figure: View {
    let muscles: [String]
    static let all = ["chest", "shoulders", "back", "arms", "core", "glutes", "legs"]
    var body: some View {
        ZStack {
            Image(uiImage: Art.image("body")).resizable().scaledToFit().brightness(0.09)
            ForEach(Self.all.filter(muscles.contains), id: \.self) { Image(uiImage: Art.image("body-" + $0)).resizable().scaledToFit().transition(.opacity) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(muscles.isEmpty ? "Front and back of a body, no muscles picked" : "Muscles worked: " + muscles.joined(separator: ", "))
    }
}
