import CoreLocation
import MapKit
import SwiftUI

/// The page of an activity with a route: the map fills the screen, and the page lies over it.
/// Pulling the page down uncovers the map, pulling it down once more leaves only its edge, and pulling it up brings it back.
/// The uncovered map moves and zooms freely, out to the whole world.
struct RouteStage<Page: View>: View {
    let run: Run, track: Track?
    @Binding var open: Bool
    @EnvironmentObject private var log: Log
    @ViewBuilder let page: Page
    @AppStorage("picture") private var look = "standard"
    @State private var tilt = false
    @State private var deep = false
    @State private var playing = false
    @State private var part: Double?
    @State private var pull: CGFloat = 0
    /// The page has been scrolled over the whole map.
    @State private var covered = false
    @State private var hand = Hand()
    /// Where the page is and whether a finger holds it. Not watched, so scrolling redraws nothing.
    private final class Hand { var y: CGFloat = 0, down = false }
    /// Where the page starts, from the top of the screen.
    private let up = 341 * U

    var body: some View {
        GeometryReader { g in
            let tall = g.size.height, low = tall - (deep ? 72 : 113) * U, shift = open ? low - up + pull : 0
            ZStack(alignment: .topLeading) {
                RouteMap(path: run.line, fine: track, look: look, tilt: tilt && open, big: open, playing: $playing, part: $part, top: 104 * U, bottom: open ? 127 * U : tall - up + 16 * U).frame(width: g.size.width, height: tall)
                shade(g.size.width)
                if covered { Color.page }
                ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        Button { set(true) } label: { Color.clear.frame(height: up).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Open the map").id("start")
                            .overlay(alignment: .bottomTrailing) { Button { playing.toggle() } label: { round(playing ? "g-pause" : "g-play", 60, 26) }.buttonStyle(Quiet()).accessibilityLabel(playing ? "Pause" : "Play the route").padding(16 * U) }
                            .simultaneousGesture(MagnifyGesture().onChanged { _ in if !open { set(true) } })
                        page.frame(maxWidth: .infinity, minHeight: tall - up, alignment: .top).background(Color.page, in: UnevenRoundedRectangle(topLeadingRadius: 14 * U, topTrailingRadius: 14 * U, style: .continuous))
                            // more of the page's colour below its end, for when the finger pulls past it
                            .background(alignment: .bottom) { Color.page.frame(height: 500).offset(y: 480) }
                    }
                    .background { ScrollPlace.reader }
                }
                .coordinateSpace(name: "page").scrollIndicators(open ? .hidden : .automatic)
                .scrolled { y in
                    hand.y = y
                    if y < -56, hand.down, !open { set(true) }
                    let over = y > up; if over != covered { covered = over; if over { playing = false } }
                }
                .held { hand.down = $0; if $0, hand.y < -56, !open { set(true) } }
                // the page slides down from its start, also when it was scrolled a little
                .onChange(of: open) { _, on in if on, hand.y > 0 { withAnimation(.spring(duration: 0.42, bounce: 0.06)) { reader.scrollTo("start", anchor: .top) } } }
                .offset(y: max(shift, 0)).allowsHitTesting(!open).accessibilityHidden(open)
                }
                if open { over(tall, low).transition(.opacity) }
            }
        }
        .ignoresSafeArea().defersSystemGestures(on: open ? .bottom : []).sensoryFeedback(.impact(weight: .light), trigger: open)
    }
    /// Dark rounds on the map, just under the glass buttons of the bar, so they are dark on every map.
    private func shade(_ w: CGFloat) -> some View {
        let top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 50
        let e = Edge26.room(w) + 22
        return ForEach(open ? [e, w - e] : [e, w - e - 56, w - e], id: \.self) { x in Circle().fill(Color(hex: 0x0C1119)).frame(width: 44, height: 44).position(x: x, y: top + 22) }.overlay {
            if open {
                // as wide as the button above it: its icon, its word and the room around them
                let word = (log.saved(run) ? "Saved" : "Save Route") as NSString, wide = word.size(withAttributes: [.font: UIFont.systemFont(ofSize: 12.5 * U, weight: .bold)]).width + 47.2 * U + 17
                Capsule().fill(Color(hex: 0x0C1119)).frame(width: wide, height: 44).position(x: w - e - 34 - wide / 2, y: top + 22)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func set(_ on: Bool) { withAnimation(.spring(duration: 0.42, bounce: 0.06)) { open = on; pull = 0; deep = false; if !on { tilt = false } } }

    private func settle(_ way: CGFloat) {
        if !deep, way < -90 { return set(false) }
        if deep, way < -320 * U { return set(false) }
        withAnimation(.spring(duration: 0.38, bounce: 0.06)) { deep = deep ? way > -40 : way > 40; pull = 0 }
    }

    /// What can be touched while the map is uncovered.
    private func over(_ tall: CGFloat, _ low: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 9 * U) {
                Menu {
                    Picker("Map", selection: $look) { Text("Standard").tag("standard"); Text("Satellite").tag("satellite") }
                } label: { round("g-layers", 40, 28.7) }.accessibilityLabel("Map type")
                Button { tilt.toggle() } label: { Text("3D").font(.u(16, .medium)).foregroundStyle(tilt ? Color.hot : .white).size(40).background(Color.page, in: Circle()) }.accessibilityAddTraits(tilt ? .isSelected : [])
            }
            .offset(x: 319 * U, y: 111 * U)
            Button { playing.toggle() } label: { round(playing ? "g-pause" : "g-play", 60, 26) }.accessibilityLabel(playing ? "Pause" : "Play the route").offset(x: 299 * U, y: low - 76 * U)
            if let part {
                Text(Units.distance(run.dist * part)).font(.u(13.4, .semibold)).monospacedDigit().foregroundStyle(.white).pad(.horizontal, 14).frame(height: 36 * U).background(Color.page, in: Capsule()).offset(x: 16 * U, y: low - 64 * U)
            }
            Color.clear.frame(height: tall - low).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { pull = min(deep ? 0 : 73 * U, $0.translation.height) }.onEnded { settle($0.predictedEndTranslation.height) })
                .onTapGesture { if deep { settle(-100) } else { set(false) } }.accessibilityElement().accessibilityLabel("Show the activity").accessibilityAddTraits(.isButton).accessibilityAction { set(false) }
                .offset(y: low)
        }
        .buttonStyle(Quiet())
    }
    private func round(_ icon: String, _ size: CGFloat, _ inner: CGFloat) -> some View { Icon(icon, inner).size(size).background(Color.page, in: Circle()) }
}

/// Apple's map with the route on it. It stays still behind the page, so scrolling the page never redraws it.
private struct RouteMap: UIViewRepresentable {
    let path: String, fine: Track?, look: String, tilt: Bool, big: Bool
    @Binding var playing: Bool
    @Binding var part: Double?
    let top, bottom: CGFloat

    func makeCoordinator() -> Pilot { Pilot() }
    func makeUIView(context: Context) -> MKMapView {
        let m = Sheet(), p = context.coordinator
        m.sized = { [weak p] in p?.sized() }
        m.delegate = p; m.overrideUserInterfaceStyle = .dark; m.isRotateEnabled = false; m.isPitchEnabled = true; m.showsCompass = false; m.showsScale = false; m.accessibilityLabel = "Map of the route"
        // else the clock's and the home line's room counts as covered, and the route ends up lower than it should
        m.insetsLayoutMarginsFromSafeArea = false; m.layoutMargins = .zero
        p.map = m; return m
    }
    func updateUIView(_ m: MKMapView, context: Context) {
        let p = context.coordinator
        p.told = { on, x in playing = on; part = x }
        p.grow(big); p.show(path); p.refine(fine)
        if p.look != look {
            p.look = look; p.veil(look != "satellite")
            if look == "satellite" { m.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic) } else {
                let c = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted); c.pointOfInterestFilter = .excludingAll; m.preferredConfiguration = c
            }
        }
        p.fit(top, bottom, tilt)
        if playing, !p.running { p.play() } else if !playing, p.running { p.pause() }
    }
    static func dismantleUIView(_ m: MKMapView, coordinator: Pilot) { coordinator.pause(); m.delegate = nil }

    @MainActor final class Pilot: NSObject, MKMapViewDelegate {
        weak var map: MKMapView?
        var look = "", told: (Bool, Double?) -> Void = { _, _ in }
        private(set) var running = false
        private var shown = "", line: [CLLocationCoordinate2D] = [], along: [Double] = [], fitted = (top: CGFloat(-1), bottom: CGFloat(-1), tilt: false, size: CGSize.zero)
        private var clock: CADisplayLink?, at = 0.0, last = 0.0, dot: Pin?

        final class Pin: MKPointAnnotation { var art = UIImage(); var ahead = false, first = false, turn = false }

        func show(_ text: String) {
            guard text != shown, let map else { return }
            shown = text; fitted.size = .zero; at = 0; stale = detail; detail = 0; if let dot { map.removeAnnotation(dot) }; dot = nil
            line = text.split(separator: " ").compactMap { p in let q = p.split(separator: ",").compactMap { Double($0) }; return q.count > 1 ? CLLocationCoordinate2D(latitude: q[0], longitude: q[1]) : nil }
            short = line.count; draw()
        }
        /// The recorded track follows the streets much closer than the short line that is there at once. The map stays where it is.
        func refine(_ t: Track?) {
            guard let a = t?.la, let b = t?.lo, a.count == b.count, a.count > short, a.count != detail, a.count != stale else { return }
            detail = a.count
            let all = zip(a, b).compactMap { x, y in if let x, let y { CLLocationCoordinate2D(latitude: x, longitude: y) } else { nil } }
            if all.count > short { line = all; draw() }
        }
        /// How many points the track on the map has, how many the short line has, and the track from before it was cut.
        /// A slate tint over the streets and under the route, so the map is as calm as in the design.
        private var sheets: [MKPolygon] = []
        func veil(_ on: Bool) {
            guard let map else { return }
            map.removeOverlays(sheets); sheets = []
            guard on else { return }
            // should the map never say that it is there, it is shown all the same
            if !ready { Task { [weak self] in try? await Task.sleep(for: .seconds(8)); self?.clear() } }
            // a calmer colour; other ways of mixing turn this map black
            let w = MKMapRect.world
            let p = MKPolygon(points: [MKMapPoint(x: w.minX, y: w.minY), MKMapPoint(x: w.maxX, y: w.minY), MKMapPoint(x: w.maxX, y: w.maxY), MKMapPoint(x: w.minX, y: w.maxY)], count: 4)
            sheets = [p]; map.insertOverlay(p, at: 0, level: .aboveRoads)
        }
        /// Until the streets are there the map is plain slate under the route, instead of Apple's empty grid.
        private var ready = false
        private var tint: UIColor { ready ? UIColor(red: 0.513, green: 0.381, blue: 0.38, alpha: 0.22) : UIColor(red: 0.18, green: 0.247, blue: 0.31, alpha: 0.92) }
        private func clear() {
            guard !ready else { return }
            ready = true
            for p in sheets { if let r = map?.renderer(for: p) as? MKPolygonRenderer { r.fillColor = tint; r.setNeedsDisplay() } }
        }
        /// Behind the page the line is thinner and has no arrow.
        private var big = false
        private func width(_ edge: Bool) -> CGFloat { big ? edge ? 7.5 : 5 : edge ? 6 : 3.9 }
        func grow(_ on: Bool) {
            guard on != big, let map else { return }
            big = on
            for l in map.overlays.compactMap({ $0 as? MKPolyline }) { if let r = map.renderer(for: l) as? MKPolylineRenderer { r.lineWidth = width(l.title == "edge"); r.setNeedsDisplay() } }
            for p in map.annotations.compactMap({ $0 as? Pin }) where p.turn { map.view(for: p)?.isHidden = !on }
        }
        private var detail = 0, short = 0, stale = 0
        private func draw() {
            guard let map else { return }
            map.removeOverlays(map.overlays.filter { o in !sheets.contains { $0 === o } }); map.removeAnnotations(map.annotations)
            guard line.count > 1 else { dot = nil; return }
            along = [0]; for i in 1..<line.count { along.append(along[i - 1] + MKMapPoint(line[i - 1]).distance(to: MKMapPoint(line[i]))) }
            let edge = MKPolyline(coordinates: line, count: line.count), top = MKPolyline(coordinates: line, count: line.count)
            edge.title = "edge"; map.addOverlays([edge, top], level: .aboveRoads)
            pin(line[line.count - 1], Self.finish()); pin(line[0], Self.start(), first: true)
            let (c, turn) = spot(0.6); pin(c, Self.arrow(turn), turn: true)
            if let dot { dot.coordinate = spot(at).0; map.addAnnotation(dot) }
        }
        private func pin(_ c: CLLocationCoordinate2D, _ art: UIImage, first: Bool = false, turn: Bool = false) { let p = Pin(); p.coordinate = c; p.art = art; p.first = first; p.turn = turn; map?.addAnnotation(p) }

        /// The place and direction at a part (0 to 1) of the way.
        private func spot(_ k: Double) -> (CLLocationCoordinate2D, Double) {
            let want = k * (along.last ?? 0), i = max(1, along.firstIndex { $0 >= want } ?? along.count - 1), len = along[i] - along[i - 1], f = len > 0 ? (want - along[i - 1]) / len : 0, a = line[i - 1], b = line[i]
            let up: Double = b.latitude - a.latitude, over: Double = b.longitude - a.longitude
            let here = CLLocationCoordinate2D(latitude: a.latitude + up * f, longitude: a.longitude + over * f)
            return (here, atan2(over * cos(a.latitude * Double.pi / 180), up))
        }

        private var wanted = (top: CGFloat(0), bottom: CGFloat(0), tilt: false)
        /// The map got its real size.
        func sized() {
            fit(wanted.top, wanted.bottom, wanted.tilt)
            // Apple's map takes a moment to settle into a new size, and until then it can end up much too far out.
            Task { for s in [0.05, 0.3, 1.0] { try? await Task.sleep(for: .seconds(s)); settle() } }
        }
        func mapViewDidFinishLoadingMap(_ m: MKMapView) { clear(); settle() }
        func mapViewDidFinishRenderingMap(_ m: MKMapView, fullyRendered: Bool) { if fullyRendered { clear() } }
        /// Whether the owner has moved or zoomed the map since it was last fitted.
        private var touched = false
        func mapView(_ m: MKMapView, regionWillChangeAnimated animated: Bool) {
            let hands = (m.subviews.first?.gestureRecognizers ?? []) + (m.gestureRecognizers ?? [])
            if hands.contains(where: { $0.state == .began || $0.state == .changed || $0.state == .ended }) { touched = true }
        }
        /// Fits the route again when it does not fill the open part of the map as it should.
        private func settle() {
            guard let map, line.count > 1, !touched, !fitted.tilt, Date.now.timeIntervalSince(moving) > 0.8, fitted.size == map.bounds.size, map.bounds.height > 300 else { return }
            guard let goal, map.visibleMapRect.width > 0 else { return }
            func off() -> Double { map.visibleMapRect.width / goal.width }
            guard off() > 1.15 || off() < 0.85 else { return }
            place(false)
            guard off() > 1.15 || off() < 0.85 else { return }
            // the camera itself always listens
            let c = map.camera.copy() as! MKMapCamera; c.centerCoordinate = MKMapPoint(x: goal.midX, y: goal.midY).coordinate; c.centerCoordinateDistance /= off(); map.setCamera(c, animated: false)
        }
        private var moving = Date.distantPast
        private func place(_ animated: Bool) {
            guard let map else { return }
            if animated { moving = .now }
            if let goal { map.setVisibleMapRect(goal, animated: animated) }
        }
        /// What the whole map has to show, also under the page, so the route fills the open part. Apple's own padding ends up far too wide when most of the map is covered.
        private var goal: MKMapRect? {
            guard let map else { return nil }
            let r = MKPolyline(coordinates: line, count: line.count).boundingMapRect, size = map.bounds.size
            let wide = size.width - 120, tall = size.height - fitted.top - fitted.bottom - 32
            guard wide > 40, tall > 40 else { return nil }
            let one = max(r.width / wide, r.height / tall, 1)
            return MKMapRect(x: r.midX - size.width / 2 * one, y: r.midY - (fitted.top + 16 + tall / 2) * one, width: size.width * one, height: size.height * one)
        }
        /// Fits the route into the part of the map that is not covered.
        func fit(_ top: CGFloat, _ bottom: CGFloat, _ tilt: Bool) {
            wanted = (top, bottom, tilt)
            guard let map, line.count > 1, map.bounds.height > 300 else { return }
            guard fitted.top != top || fitted.bottom != bottom || fitted.tilt != tilt || fitted.size != map.bounds.size else { return }
            let first = fitted.size != map.bounds.size, turned = !first && fitted.tilt != tilt, moved = fitted.top != top || fitted.bottom != bottom; fitted = (top, bottom, tilt, map.bounds.size)
            if turned, !moved { let c = map.camera.copy() as! MKMapCamera; c.pitch = tilt ? 60 : 0; map.setCamera(c, animated: true); return }
            touched = false
            if turned, map.camera.pitch > 0, !tilt { let c = map.camera.copy() as! MKMapCamera; c.pitch = 0; map.setCamera(c, animated: false) }
            place(!first)
        }

        func play() {
            guard line.count > 1, let map else { return }
            running = true; if at >= 1 { at = 0 }
            if dot == nil { let p = Pin(); p.art = Self.runner(); p.ahead = true; p.coordinate = spot(at).0; dot = p; map.addAnnotation(p) }
            last = 0; let c = CADisplayLink(target: self, selector: #selector(step)); c.add(to: .main, forMode: .common); clock = c
        }
        func pause() { running = false; clock?.invalidate(); clock = nil }
        @objc private func step(_ c: CADisplayLink) {
            if last > 0 { at = min(1, at + (c.timestamp - last) / 14) }; last = c.timestamp
            dot?.coordinate = spot(at).0
            let shownNow = (at * 100).rounded() / 100
            if at >= 1 { pause(); if let dot { map?.removeAnnotation(dot) }; dot = nil; told(false, nil) } else if shownNow != reported { reported = shownNow; told(true, shownNow) }
        }
        private var reported = -1.0

        func mapView(_ m: MKMapView, rendererFor o: any MKOverlay) -> MKOverlayRenderer {
            if let p = o as? MKPolygon { let r = MKPolygonRenderer(polygon: p); r.fillColor = tint; return r }
            guard let l = o as? MKPolyline else { return MKOverlayRenderer(overlay: o) }
            let r = MKPolylineRenderer(polyline: l), edge = l.title == "edge"
            r.strokeColor = edge ? UIColor(white: 0.08, alpha: 0.85) : UIColor(red: 0.98, green: 0.28, blue: 0.01, alpha: 1); r.lineWidth = width(edge); r.lineCap = .round; r.lineJoin = .round
            return r
        }
        func mapView(_ m: MKMapView, viewFor a: any MKAnnotation) -> MKAnnotationView? {
            guard let p = a as? Pin else { return nil }
            let v = m.dequeueReusableAnnotationView(withIdentifier: "pin") ?? MKAnnotationView(annotation: a, reuseIdentifier: "pin")
            v.annotation = a; v.image = p.art; v.isHidden = p.turn && !big; v.isEnabled = false; v.displayPriority = .required; v.collisionMode = .none; v.zPriority = p.ahead ? .max : p.first ? .defaultSelected : .defaultUnselected; v.isAccessibilityElement = false
            return v
        }

        private static func draw(_ s: CGFloat, _ f: (CGContext, CGRect) -> Void) -> UIImage { UIGraphicsImageRenderer(size: CGSize(width: s, height: s)).image { f($0.cgContext, CGRect(x: 0, y: 0, width: s, height: s)) } }
        private static func start() -> UIImage { draw(17) { c, r in UIColor(white: 0.08, alpha: 1).setFill(); c.fillEllipse(in: r); UIColor(red: 0.5, green: 0.86, blue: 0.27, alpha: 1).setFill(); c.fillEllipse(in: r.insetBy(dx: 1.2, dy: 1.2)) } }
        private static func runner() -> UIImage { draw(20) { c, r in UIColor.white.setFill(); c.fillEllipse(in: r); UIColor(red: 0.99, green: 0.32, blue: 0, alpha: 1).setFill(); c.fillEllipse(in: r.insetBy(dx: 3.5, dy: 3.5)) } }
        private static func finish() -> UIImage {
            draw(17) { c, r in
                UIColor(white: 0.08, alpha: 1).setFill(); c.fillEllipse(in: r); c.addEllipse(in: r.insetBy(dx: 1.8, dy: 1.8)); c.clip(); UIColor.white.setFill()
                for x in 0..<4 { for y in 0..<4 where (x + y) % 2 == 0 { c.fill(CGRect(x: 1.8 + CGFloat(x) * 3.35, y: 1.8 + CGFloat(y) * 3.35, width: 3.35, height: 3.35)) } }
            }
        }
        private static func arrow(_ turn: Double) -> UIImage {
            draw(16) { c, r in
                c.translateBy(x: 8, y: 8); c.rotate(by: turn); c.setLineCap(.round); c.setLineJoin(.round)
                for (w, k) in [(6.0, UIColor(white: 0.08, alpha: 0.85)), (3.4, UIColor(red: 0.98, green: 0.28, blue: 0.01, alpha: 1))] { c.setLineWidth(w); c.setStrokeColor(k.cgColor); c.move(to: CGPoint(x: -4, y: 2)); c.addLine(to: CGPoint(x: 0, y: -3)); c.addLine(to: CGPoint(x: 4, y: 2)); c.strokePath() }
            }
        }
    }
}

private final class Sheet: MKMapView {
    var sized: () -> Void = {}
    private var was = CGSize.zero
    override func layoutSubviews() { super.layoutSubviews(); if bounds.size != was { was = bounds.size; sized() } }
}

/// The town an activity started in, asked from Apple once for each spot and then remembered.
@MainActor
final class Places: ObservableObject {
    static let shared = Places()
    @Published private(set) var names = UserDefaults.standard.dictionary(forKey: "places") as? [String: String] ?? [:]
    private var waiting: [String] = [], busy = false

    static func key(_ r: Run) -> String? {
        let q = r.line.prefix { $0 != " " }.split(separator: ",").compactMap { Double($0) }
        return q.count > 1 ? String(format: "%.2f,%.2f", q[0], q[1]) : nil
    }
    func name(_ r: Run) -> String { Self.key(r).flatMap { names[$0] } ?? "" }
    func want(_ r: Run) {
        guard let k = Self.key(r), names[k] == nil, !waiting.contains(k) else { return }
        waiting.append(k); if !busy { busy = true; Task { await work() } }
    }
    private func work() async {
        while let k = waiting.first {
            let q = k.split(separator: ",").compactMap { Double($0) }
            do {
                let p = try await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: q[0], longitude: q[1])).first
                names[k] = [p?.locality ?? p?.subAdministrativeArea, p?.administrativeArea ?? p?.country].compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")
                UserDefaults.standard.set(names, forKey: "places")
            } catch { break }
            waiting.removeFirst(); try? await Task.sleep(for: .seconds(1.5))
        }
        waiting = []; busy = false
    }
}
