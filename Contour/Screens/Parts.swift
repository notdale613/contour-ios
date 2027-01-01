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
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; c.totalCostLimit = 90_000_000; return c }()
    @AppStorage("picture") private var look = "standard"

    private func key(_ w: CGFloat) -> NSString { "\(run.id) \(run.line.count) \(Int(w)) \(look)" as NSString }
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(.tertiarySystemBackground)
                if let image = image ?? Self.cache.object(forKey: key(g.size.width)) { Image(uiImage: image).resizable().scaledToFill() }
            }
            .task(id: look + run.line) { await draw(g.size) }
            // given back when it scrolls away, the newest ones stay in the cache
            .onDisappear { image = nil }
        }
        .frame(height: height * U)
        .clipped()
        .accessibilityLabel("Map of the route")
    }

    private func draw(_ size: CGSize) async {
        guard size.width > 10 else { return }
        let key = key(size.width), run = run, calm = look != "satellite"
        if let have = Self.cache.object(forKey: key) { image = have; return }
        let path = await Task.detached(priority: .userInitiated) { run.path }.value
        guard path.count > 1, !Task.isCancelled else { return }
        let o = MKMapSnapshotter.Options()
        let line = MKPolyline(coordinates: path, count: path.count), b = line.boundingMapRect
        let pad = max(b.width, b.height, 800) * 0.2
        o.mapRect = b.insetBy(dx: -pad, dy: -pad); o.size = size
        if !calm { o.preferredConfiguration = MKHybridMapConfiguration() } else { o.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted) }
        o.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        o.pointOfInterestFilter = .excludingAll
        guard let shot = try? await MKMapSnapshotter(options: o).start(), !Task.isCancelled else { return }
        let sharp = UIGraphicsImageRendererFormat.preferred()
        // painted away from the screen, so the feed keeps moving
        let made = await Task.detached(priority: .userInitiated) { UIGraphicsImageRenderer(size: size, format: sharp).image { _ in
            shot.image.draw(at: .zero)
            // calmer colours, like the map of the activity itself
            if calm { UIColor(white: 0.5, alpha: 0.4).setFill(); UIRectFillUsingBlendMode(CGRect(origin: .zero, size: size), .saturation); UIColor(red: 0.067, green: 0.039, blue: 0.055, alpha: 1).setFill(); UIRectFillUsingBlendMode(CGRect(origin: .zero, size: size), .plusLighter) }
            let p = UIBezierPath()
            for (i, c) in path.enumerated() { let q = shot.point(for: c); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
            p.lineCapStyle = .round; p.lineJoinStyle = .round
            p.lineWidth = 4; UIColor(white: 0.08, alpha: 0.85).setStroke(); p.stroke()
            p.lineWidth = 2.4; UIColor(red: 0.84, green: 0.25, blue: 0.03, alpha: 1).setStroke(); p.stroke()
        } }.value
        Self.cache.setObject(made, forKey: key, cost: Int(made.size.width * made.size.height * made.scale * made.scale) * 4)
        if !Task.isCancelled { image = made }
    }
}

/// Front and back of a body, with the muscles that worked in orange.
struct Figure: View {
    /// Where each muscle is, as a small mask made from its picture.
    private static let wide = 135, tall = 184
    private static let masks: [String: [UInt8]] = Dictionary(uniqueKeysWithValues: all.map { m in
        var d = [UInt8](repeating: 0, count: wide * tall * 4)
        d.withUnsafeMutableBytes { b in
            guard let i = Art.image("body-" + m).cgImage, let c = CGContext(data: b.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.draw(i, in: CGRect(x: 0, y: 0, width: wide, height: tall))
        }
        return (m, stride(from: 3, to: d.count, by: 4).map { d[$0] })
    })
    /// The muscle under a finger, or the nearest one a few points away.
    static func muscle(at p: CGPoint, in size: CGSize) -> String? {
        let x = Int(p.x / size.width * CGFloat(wide)), y = Int(p.y / size.height * CGFloat(tall))
        for far in [0, 2, 4, 6] {
            for m in all {
                guard let mask = masks[m] else { continue }
                for dy in [-far, 0, far] { for dx in [-far, 0, far] {
                    let a = x + dx, b = y + dy
                    if a >= 0, b >= 0, a < wide, b < tall, mask[b * wide + a] > 90 { return m }
                } }
            }
        }
        return nil
    }
    let muscles: [String]
    static let all = ["chest", "shoulders", "back", "arms", "core", "glutes", "legs"]
    var body: some View {
        ZStack {
            Image(uiImage: Art.image("body")).resizable().scaledToFit().brightness(0.09)
            ForEach(Self.all.filter(muscles.contains), id: \.self) { Image(uiImage: Art.image("body-" + $0)).resizable().scaledToFit().transition(.opacity) }
        }
        .accessibilityElement(children: .ignore)
        .contentShape(Rectangle())
        .accessibilityLabel(muscles.isEmpty ? "Front and back of a body, no muscles picked" : "Muscles worked: " + muscles.joined(separator: ", "))
    }
}
