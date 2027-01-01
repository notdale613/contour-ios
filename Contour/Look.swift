import SwiftUI

/// Every size in the design is written for a 375 point wide iPhone and grows with the screen.
let U: CGFloat = MainActor.assumeIsolated { UIScreen.main.bounds.width / 375 }

/// A worked out length in the design's points.
func pt(_ v: Double) -> CGFloat { CGFloat(v) * U }

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let hot = Color(hex: 0xEB3A04)
    static let page = Color(hex: 0x141414)
    static let raised = Color(hex: 0x1E1E1C)
    static let field = Color(hex: 0x3B3A38)
    static let line = Color(hex: 0x434240)
    static let soft = Color.white
    static let dim = Color(hex: 0xA9A9A4)
    static let faint = Color(hex: 0x6D6B66)
    static let skin = Color(hex: 0x503732)
    static let good = Color(hex: 0x87E44D)
}

/// A letter size of the design. Small letters stand a little closer together than the system sets them.
struct Letters {
    let size: CGFloat, weight: Font.Weight
    static func u(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Letters { Letters(size: size, weight: weight) }
    var font: Font { .system(size: size * U, weight: weight) }
    var tight: CGFloat { (size < 13 ? -0.32 : size < 15 ? -0.23 : size < 16 ? -0.08 : size < 19 ? 0 : 0.18) * U }
}
extension Text { func font(_ l: Letters) -> Text { font(l.font).kerning(l.tight) } }

extension View {
    func font(_ l: Letters) -> some View { font(l.font).kerning(l.tight) }
    func size(_ w: CGFloat, _ h: CGFloat? = nil) -> some View { frame(width: w * U, height: (h ?? w) * U) }
    func pad(_ e: Edge.Set, _ n: CGFloat) -> some View { padding(e, n * U) }
    func wide(_ a: Alignment = .leading) -> some View { frame(maxWidth: .infinity, alignment: a) }
    /// Like onAppear, but only the first time: coming back from another tab must not fill a form again.
    func once(_ f: @escaping () -> Void) -> some View { modifier(Once(f: f)) }
    /// The whole row answers a tap, not only its words.
    func tappable() -> some View { contentShape(Rectangle()) }
    /// A screen under a navigation bar in the app's own grey.
    func bar(_ title: String, solid: Bool = true) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .modifier(BarColour(on: solid))
    }
    /// Tells how far a scroll view has moved: above zero going down the page, below zero when pulled past the top.
    func scrolled(_ f: @escaping (CGFloat) -> Void) -> some View { modifier(Scrolled(told: f)) }
    /// Tells whether a finger is moving the page, so a bounce is not taken for a pull.
    func held(_ f: @escaping (Bool) -> Void) -> some View { modifier(Held(told: f)) }
}

private struct Once: ViewModifier {
    let f: () -> Void
    @State private var did = false
    func body(content: Content) -> some View { content.onAppear { if !did { did = true; f() } } }
}

/// How far the buttons of the system's bar stay from the edge.
enum Edge26 { static func room(_ width: CGFloat) -> CGFloat { width >= 414 ? 20 : 16 } }

private struct BarColour: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            let page = content.toolbarBackground(Color.page, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
            // the shade under the glass would make the tabs darker than the bar above them
            if #available(iOS 26.0, *) { page.scrollEdgeEffectHidden(true, for: .top) } else { page }
        } else { content }
    }
}

private struct Scrolled: ViewModifier {
    let told: (CGFloat) -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { ($0.contentOffset.y + $0.contentInsets.top).rounded() } action: { _, y in told(y) }
        } else {
            content.onPreferenceChange(ScrollPlace.self) { told(-$0) }
        }
    }
}
private struct Held: ViewModifier {
    let told: (Bool) -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) { content.onScrollPhaseChange { _, now in told(now == .interacting) } } else {
            content.simultaneousGesture(DragGesture(minimumDistance: 2).onChanged { _ in told(true) }.onEnded { _ in told(false) })
        }
    }
}
/// Before iOS 18 the content itself has to report where it is, in a space called "page".
struct ScrollPlace: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
    @MainActor static var reader: some View { GeometryReader { g in Color.clear.preference(key: ScrollPlace.self, value: g.frame(in: .named("page")).minY) } }
}

// MARK: Pictures

/// The icons and badges in web/img.
@MainActor
enum Art {
    private static var kept: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage {
        if let i = kept[name] { return i }
        let i = Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "web/img").flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0) } ?? UIImage()
        kept[name] = i; return i
    }
    /// A tab bar icon at the size the bar draws it.
    static func tab(_ name: String, _ size: CGFloat = 25.2) -> UIImage {
        let s = CGSize(width: size, height: size)
        return UIGraphicsImageRenderer(size: s).image { c in
            image(name).draw(in: CGRect(origin: .zero, size: s))
            // the bar's glass makes the chosen icon paler, so it starts a little stronger
            if name.hasSuffix("-on") { UIColor(red: 0.965, green: 0.34, blue: 0.11, alpha: 1).setFill(); c.cgContext.setBlendMode(.sourceAtop); c.cgContext.fill(CGRect(origin: .zero, size: s)) }
        }.withRenderingMode(.alwaysOriginal)
    }
    static func face(_ letter: String, on: Bool) -> UIImage {
        let s = CGSize(width: 24, height: 24)
        return UIGraphicsImageRenderer(size: s).image { c in
            UIColor(Color.skin).setFill(); c.cgContext.fillEllipse(in: CGRect(origin: .zero, size: s))
            let t = NSAttributedString(string: letter, attributes: [.font: UIFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: UIColor.white]), b = t.size()
            t.draw(at: CGPoint(x: (s.width - b.width) / 2, y: (s.height - b.height) / 2 - 0.5))
        }.withRenderingMode(.alwaysOriginal)
    }
    static func kind(_ k: String) -> String { ["run": "g-run", "walk": "g-walk", "hike": "g-hike", "ride": "g-bike", "swim": "g-swim", "strength": "g-strength"][k] ?? "g-timer" }
}

struct Icon: View {
    let name: String, size: CGFloat
    init(_ name: String, _ size: CGFloat) { self.name = name; self.size = size }
    var body: some View { Image(uiImage: Art.image(name)).resizable().scaledToFit().size(size).accessibilityHidden(true) }
}

/// An icon in one colour.
struct Tinted: View {
    let name: String, size: CGFloat, color: Color
    init(_ name: String, _ size: CGFloat, _ color: Color) { self.name = name; self.size = size; self.color = color }
    var body: some View { color.mask { Icon(name, size) }.size(size).accessibilityHidden(true) }
}

struct Face: View {
    let size: CGFloat
    @EnvironmentObject private var log: Log
    var body: some View {
        Text(log.letter).font(.u(size * 0.54, .medium)).foregroundStyle(.white).offset(y: -size * 0.02 * U)
            .size(size).background(Color.skin, in: Circle()).accessibilityHidden(true)
    }
}

/// The thin arrow at the end of a row.
struct Go: View {
    var body: some View {
        Path { p in p.move(to: CGPoint(x: 3.6 * U, y: 1.9 * U)); p.addLine(to: CGPoint(x: 9.1 * U, y: 7.5 * U)); p.addLine(to: CGPoint(x: 3.6 * U, y: 13.1 * U)) }
            .stroke(Color(hex: 0xCFCFCE), style: StrokeStyle(lineWidth: 1.2 * U, lineCap: .round, lineJoin: .round)).size(15).accessibilityHidden(true)
    }
}

// MARK: Bar buttons. On iOS 26 the bar itself makes them round glass.

struct BarIcon: View {
    let name: String
    var size: CGFloat = 25.2
    init(_ name: String, _ size: CGFloat = 25.2) { self.name = name; self.size = size }
    var body: some View {
        // 24 wide, because the bar adds ten on each side and is 44 high: that makes a circle
        if #available(iOS 26.0, *) { Icon(name, size).offset(x: name == "g-search" ? -0.8 : 0, y: name == "g-search" ? -1.2 : 0).frame(width: 24, height: 24) } else { Icon(name, size).size(38).background(Color.white.opacity(0.07), in: Circle()) }
    }
}

/// Keeps two bar buttons apart, so each one is its own circle.
struct Gap: ToolbarContent {
    let place: ToolbarItemPlacement
    var body: some ToolbarContent {
        if #available(iOS 26.0, *) { ToolbarSpacer(.fixed, placement: place) }
    }
}

// MARK: Buttons

struct Pill: ButtonStyle {
    enum Look { case fill, outline, hot, grey }
    var look = Look.outline, height: CGFloat = 34, size: CGFloat = 12.8, wide = true, side: CGFloat = 14
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.u(size - 0.3, .bold)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(look == .hot ? Color.hot : .white)
            .padding(.horizontal, side * U)
            .frame(maxWidth: wide ? .infinity : nil).frame(height: height * U)
            .background { switch look { case .fill: Capsule().fill(Color.hot); case .grey: Capsule().fill(Color.field); default: Color.clear } }
            .overlay { switch look { case .outline: Capsule().strokeBorder(.white.opacity(0.17), lineWidth: 0.9); case .hot: Capsule().strokeBorder(Color.hot.opacity(0.6), lineWidth: 0.9); default: EmptyView() } }
            .contentShape(Capsule()).opacity(c.isPressed ? 0.6 : 1)
    }
}

/// Dims a row while it is held, without changing its looks.
struct Quiet: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.contentShape(Rectangle()).opacity(c.isPressed ? 0.55 : 1) }
}

// MARK: Building blocks

/// A full width band with the thin black gap under it.
struct Band<Content: View>: View {
    var gap: CGFloat = 3
    @ViewBuilder let content: Content
    var body: some View { VStack(alignment: .leading, spacing: 0) { content }.wide().background(Color.page).pad(.bottom, gap) }
}

struct Tile<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }.padding(16 * U).wide()
            .background(Color.page, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous))
    }
}

struct Heading: View {
    let text: String, size: CGFloat
    init(_ t: String, _ size: CGFloat = 12.4) { text = t; self.size = size }
    var body: some View { Text(text).font(.u(size, .bold)).foregroundStyle(.white) }
}

/// The black strip with a small capital title, as in Settings.
struct Strip: View {
    let title: String
    var note = "", height: CGFloat = 45, down: CGFloat = 4.3
    init(_ t: String, _ note: String = "", height: CGFloat = 45, down: CGFloat = 4.3) { title = t; self.note = note; self.height = height; self.down = down }
    var body: some View {
        HStack { Text(title.uppercased()).font(.u(11, .bold)); Spacer(); Text(note).font(.u(11)).foregroundStyle(Color.dim) }
            .offset(y: down * U).pad(.horizontal, 16).frame(height: height * U).wide().background(.black).accessibilityAddTraits(.isHeader)
    }
}

/// A small name over a big number.
struct Num: View {
    let name: String, value: String
    var align = HorizontalAlignment.leading
    var body: some View {
        VStack(alignment: align, spacing: 0) {
            Text(name).font(.u(11)).frame(height: 15 * U)
            Text(value).font(.u(16.9, .bold)).lineLimit(1).frame(height: 24 * U)
        }
        .foregroundStyle(.white).accessibilityElement(children: .combine)
    }
}

struct Tabs: View {
    let names: [String]
    @Binding var pick: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(names.indices, id: \.self) { i in
                Button { withAnimation(.snappy(duration: 0.28)) { pick = i } } label: {
                    Text(names[i]).font(.u(15.3, .bold)).foregroundStyle(pick == i ? .white : Color(hex: 0xC2C2BD))
                        .offset(y: -1.3 * U).wide(.center).frame(height: 55 * U)
                        .overlay(alignment: .bottom) { if pick == i { Rectangle().fill(Color.hot).frame(height: 2 * U) } }
                }
                .buttonStyle(Quiet()).accessibilityAddTraits(pick == i ? .isSelected : [])
            }
        }
        .pad(.horizontal, 24).background(Color.page).overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5).offset(y: 0.5) }
    }
}

struct Empty: View {
    let art: String, title: String, text: String
    var body: some View {
        VStack(spacing: 8 * U) {
            Icon(art, 96); Text(title).font(.u(16.8, .bold)); Text(text).font(.u(13)).foregroundStyle(Color.dim).multilineTextAlignment(.center)
        }
        .foregroundStyle(.white).padding(30 * U).wide(.center)
    }
}
