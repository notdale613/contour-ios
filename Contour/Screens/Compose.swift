import ImageIO
import PhotosUI
import SwiftUI

// Whoever opens one of these pages hands over how to close it, so they need nothing from the environment for that.

/// Writing something for the own feed.
struct PostView: View {
    var pickFirst = false
    let dismiss: () -> Void
    @EnvironmentObject private var log: Log
    @State private var text = ""
    @State private var talk = true
    @State private var leaving = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var pictures: [UIImage] = []
    @State private var fetching = false
    @State private var picking = false
    @State private var busy = false
    @State private var failed = false
    @State private var unread = false
    @FocusState private var typing: Bool
    private var begun: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pictures.isEmpty || !picked.isEmpty }
    private var ready: Bool { !busy && !fetching && (!pictures.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14 * U) {
                    TextField("", text: $text, prompt: Text("What’s going on?").foregroundStyle(Color(hex: 0x8A8A86)), axis: .vertical).font(.u(19)).tint(.blue).focused($typing).foregroundStyle(.white)
                    Pictures(pictures: $pictures, picked: $picked, loading: fetching)
                }
                .padding(16 * U).pad(.top, 3)
            }
            .background(.black)
            // Drawn by the page and not by the system's bar: there Publish could stay behind what was typed.
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Button { if begun { leaving = true } else { dismiss() } } label: { Icon("g-close", 29).frame(width: 44, height: 44).modifier(Round()).contentShape(Circle()) }.accessibilityLabel("Close")
                    Spacer()
                    Button { send() } label: {
                        Text("Publish").font(.u(16, .semibold)).foregroundStyle(ready ? .white : .black).padding(.horizontal, 16).frame(minWidth: 88).frame(height: 44)
                            .background(ready ? Color.hot : Color(hex: 0x5A5A5A), in: Capsule()).contentShape(Capsule())
                    }
                    .disabled(!ready)
                }
                .buttonStyle(Quiet()).padding(.horizontal, 16).frame(height: 54, alignment: .top).background(Color.page)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 24 * U) {
                    Button { talk.toggle() } label: {
                        HStack(spacing: 17 * U) {
                            RoundedRectangle(cornerRadius: 3 * U).fill(talk ? Color.hot : .clear).strokeBorder(Color.hot, lineWidth: 1.5).size(22).overlay { if talk { Image(systemName: "checkmark").font(.u(12, .heavy)).foregroundStyle(Color.raised) } }
                            Text("Allow Comments").font(.u(13)).foregroundStyle(Color(hex: 0xC4C4BF))
                        }
                        .frame(height: 44 * U).tappable()
                    }
                    .buttonStyle(Quiet()).accessibilityAddTraits(talk ? .isSelected : [])
                    Spacer()
                    Button { typing.toggle() } label: { Tinted("g-text", 32, .hot).size(32, 44) }.accessibilityLabel("Keyboard")
                    Button { picking = true } label: { Tinted("g-photo", 33, .hot).size(33, 44) }.accessibilityLabel("Add photos")
                }
                .foregroundStyle(Color.hot).pad(.leading, 25).pad(.trailing, 16).frame(height: 64 * U).background(Color.raised).overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 0.5) }
            }
            // while it is being saved nothing else may open over it, or the page could not close
            .toolbar(.hidden, for: .navigationBar).disabled(busy)
            .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: 6, matching: .images)
            .task(id: picked) { await fetch() }
            .onAppear { if pickFirst { picking = true } else { typing = true } }
            .alert("Could not save. Try again.", isPresented: $failed) {}
            .alert("Some photos could not be read.", isPresented: $unread) {}
            .alert("Discard this post?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Writing", role: .cancel) {} }
            .onDisappear { if !picking { Kept.items = [:] } }
            .interactiveDismissDisabled(begun || busy)
        }
    }
    /// Photos can take a while to come from iCloud. Until they are here nothing can be saved without them.
    private func fetch() async {
        guard !picked.isEmpty || !pictures.isEmpty else { fetching = false; return }
        fetching = true; let got = await load(picked)
        if !Task.isCancelled { pictures = got; fetching = false; if got.count < picked.count { unread = true; picked = picked.filter(Kept.has) } }
    }
    private func send() {
        busy = true
        Task {
            let c = Calendar.current.dateComponents([.hour, .minute], from: .now), ph = await log.keep(pictures)
            var o: [String: Any] = ["day": Day.text(.now), "time": String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0), "text": text.trimmingCharacters(in: .whitespacesAndNewlines), "talk": talk]
            if !ph.isEmpty { o["ph"] = ph }
            if ph.count == pictures.count, await log.save("posts/n\(Int(Date.now.timeIntervalSince1970 * 1000))", o) { dismiss() } else { busy = false; failed = true }
        }
    }
}

/// The round glass of a bar button, for a bar the page draws itself.
private struct Round: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.glassEffect(.regular.interactive(), in: Circle()) } else { content.background(Color.white.opacity(0.07), in: Circle()) }
    }
}

/// Photos already fetched while something is being written, so leaving one out does not fetch the others again.
@MainActor
private enum Kept {
    static var items: [PhotosPickerItem: UIImage] = [:]
    static func has(_ i: PhotosPickerItem) -> Bool { items[i] != nil }
}

@MainActor
func load(_ items: [PhotosPickerItem]) async -> [UIImage] {
    var out: [UIImage] = []
    for i in items { if let p = Kept.items[i] { out.append(p) } else if let d = try? await i.loadTransferable(type: Data.self), let p = await small(d) { Kept.items[i] = p; out.append(p) } }
    return out
}

/// The picture at the size it is kept in, made away from the screen, so photos of any size never hold up the app.
private func small(_ d: Data) async -> UIImage? {
    await Task.detached(priority: .userInitiated) {
        guard let s = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let c = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary) else { return nil }
        return UIImage(cgImage: c)
    }.value
}

/// Chosen pictures, each with a button to leave it out.
struct Pictures: View {
    @Binding var pictures: [UIImage]
    @Binding var picked: [PhotosPickerItem]
    var loading = false
    var body: some View {
        if loading { ProgressView().tint(.white).frame(height: 44 * U) }
        if !pictures.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8 * U) {
                    ForEach(Array(pictures.enumerated()), id: \.offset) { i, p in
                        Image(uiImage: p).resizable().scaledToFill().size(116).clipShape(RoundedRectangle(cornerRadius: 10 * U))
                            .overlay(alignment: .topTrailing) { Button { if picked.count == pictures.count { picked.remove(at: i) }; pictures.remove(at: i) } label: { Image(systemName: "xmark.circle.fill").font(.u(20)).foregroundStyle(.white, .black.opacity(0.6)).size(38) }.accessibilityLabel("Remove photo").disabled(loading) }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Typing in an activity that no watch recorded.
struct AddView: View {
    let dismiss: () -> Void
    @EnvironmentObject private var log: Log
    @State private var title = ""
    @State private var notes = ""
    @State private var kind = "run"
    @State private var at = Date.now
    @State private var sec = 0
    @State private var leaving = false
    @State private var dist = ""
    @State private var climb = ""
    @State private var beats = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var pictures: [UIImage] = []
    @State private var fetching = false
    @State private var setDay = false
    @State private var setTime = false
    @State private var busy = false
    @State private var problem = ""
    static let kinds = [("run", "Run"), ("walk", "Walk"), ("hike", "Hike"), ("ride", "Ride"), ("swim", "Swim"), ("strength", "Weight Training"), ("soccer", "Soccer"), ("other", "Workout")]
    private var name: String { Self.kinds.first { $0.0 == kind }?.1 ?? "Workout" }
    private var far: Bool { !["strength", "soccer", "other"].contains(kind) }
    private var ready: Bool { sec > 0 && !busy && !fetching && (!far || number(dist) ?? 0 > 0) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16.5 * U) {
                    TextField("", text: $title, prompt: hint(part + " " + name)).modifier(Box(height: 54))
                    TextField("", text: $notes, prompt: hint("How’d it go? Write down more about your activity."), axis: .vertical).lineSpacing(2.5 * U).lineLimit(3...8).frame(minHeight: 66 * U, alignment: .top).modifier(Box(height: 93))
                    Menu { Picker("Kind", selection: $kind) { ForEach(Self.kinds, id: \.0) { Text($0.1).tag($0.0) } } } label: { drop(name) { Icon(Art.kind(kind), 18) } }
                    PhotosPicker(selection: $picked, maxSelectionCount: 6, matching: .images) {
                        VStack(spacing: 7 * U) { Icon("g-photo", 25); Text("Add Photos").font(.u(12.5, .bold)) }.foregroundStyle(.white)
                            .wide(.center).frame(height: 116 * U).background(Color.field, in: RoundedRectangle(cornerRadius: 8 * U))
                    }
                    Pictures(pictures: $pictures, picked: $picked, loading: fetching)
                    Text("Activity Stats").font(.u(19.9, .bold)).pad(.top, 31)
                    Button { withAnimation { setDay.toggle() } } label: { drop(Day.when(Day.text(at), clock)) { Icon("g-cal", 17) } }
                    if setDay { DatePicker("Date and time", selection: $at, in: ...Date.now).datePickerStyle(.graphical).labelsHidden() }
                    Button { withAnimation { setTime.toggle() } } label: { drop(String(format: "%02d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60), grey: sec == 0) { Icon("g-clock", 17).opacity(sec == 0 ? 0.57 : 1) } }
                    if setTime { Clock(sec: $sec) }
                    if far { TextField("", text: $dist, prompt: hint("Distance (\(Units.short))")).keyboardType(.decimalPad).modifier(Box(height: 54)) }
                    if far { TextField("", text: $climb, prompt: hint("Elevation gain (\(Units.metric ? "m" : "ft")), optional")).keyboardType(.decimalPad).modifier(Box(height: 54)) }
                    TextField("", text: $beats, prompt: hint("Average heart rate, optional")).keyboardType(.numberPad).modifier(Box(height: 54))
                    if !problem.isEmpty { Text(problem).font(.u(13)).foregroundStyle(Color.hot) }
                }
                .foregroundStyle(.white).pad(.horizontal, 16).pad(.top, 19).pad(.bottom, 20)
            }
            .background(Color.page).buttonStyle(Quiet()).scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) {
                Button { save() } label: { Text("Save Activity").font(.u(16, .semibold)).foregroundStyle(.white.opacity(ready ? 1 : 0.4)).wide(.center).frame(height: 47 * U).background(ready ? Color.hot : Color(hex: 0x5C210F), in: Capsule()) }
                    .overlay(alignment: .top) { if !ready, !busy, !fetching, sec > 0 || !dist.isEmpty || !title.isEmpty || !notes.isEmpty { Text(sec == 0 ? far ? "Add the time and the distance to save it" : "Add the time to save it" : "Add the distance to save it").font(.u(11)).foregroundStyle(Color.soft).offset(y: -18 * U) } }
                    .buttonStyle(Quiet()).disabled(!ready).pad(.horizontal, 16).pad(.top, 10).pad(.bottom, 5).background(Color.page)
            }
            .bar("Add Activity").disabled(busy)
            .task(id: picked) { await fetch() }
            .onDisappear { Kept.items = [:] }
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Cancel") { if sec > 0 || !title.isEmpty || !notes.isEmpty || !pictures.isEmpty || !dist.isEmpty || !climb.isEmpty || !beats.isEmpty { leaving = true } else { dismiss() } }.foregroundStyle(.white).disabled(busy) } }
            .alert("Discard this activity?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Writing", role: .cancel) {} }
        }
    }
    private var clock: String { let c = Calendar.current.dateComponents([.hour, .minute], from: at); return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }
    private var part: String { let h = Calendar.current.component(.hour, from: at); return h < 12 ? "Morning" : h < 17 ? "Afternoon" : h < 21 ? "Evening" : "Night" }
    private func hint(_ t: String) -> Text { Text(t).foregroundStyle(Color(hex: 0x8A8A86)) }
    /// A comma is the decimal point, or parts the thousands when a point follows it.
    private func number(_ s: String) -> Double? { let t = s.trimmingCharacters(in: .whitespaces); return Double(t.contains(".") ? t.replacingOccurrences(of: ",", with: "") : t.replacingOccurrences(of: ",", with: ".")) }
    private func drop(_ t: String, grey: Bool = false, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 5 * U) { icon(); Text(t).font(.system(size: 16 * U)); Spacer(); Icon("g-more", 15.3) }.foregroundStyle(grey ? Color(hex: 0x8A8A86) : .white).modifier(Box(height: 53))
    }
    /// Photos can take a while to come from iCloud. Until they are here nothing can be saved without them.
    private func fetch() async {
        guard !picked.isEmpty || !pictures.isEmpty else { fetching = false; return }
        fetching = true; let got = await load(picked)
        if !Task.isCancelled { pictures = got; fetching = false; if got.count < picked.count { problem = "Some photos could not be read."; picked = picked.filter(Kept.has) } }
    }
    private func save() {
        let metres = far ? (number(dist) ?? 0) * Units.length : 0, bpm = number(beats)
        if metres / Double(sec) > (kind == "ride" ? 28 : 10.5) { problem = "That pace is faster than possible. Check the distance and time."; return }
        if !beats.isEmpty, !(35...230).contains(bpm ?? 0) { problem = "Check the heart rate."; return }
        if far, !climb.isEmpty, number(climb) == nil { problem = "Check the elevation gain."; return }
        problem = ""; busy = true
        Task {
            let c = Calendar.current.dateComponents([.hour, .minute], from: at), day = Day.text(at)
            var o: [String: Any] = ["day": day, "time": String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0), "kind": kind, "title": title.trimmingCharacters(in: .whitespaces), "from": "Typed in", "sec": sec, "dist": Int(metres.rounded())]
            if !notes.isEmpty { o["notes"] = String(notes.prefix(2000)) }
            if let bpm { o["hr"] = Int(bpm) }
            if far, let e = number(climb), e > 0 { o["elev"] = Units.metric ? e : (e * 0.3048 * 100).rounded() / 100 }
            if kind == "run", let s = log.settings.shoes.first(where: { $0.id == log.settings.shoe }), day >= s.since { o["shoe"] = s.id }
            let ph = await log.keep(pictures); if !ph.isEmpty { o["ph"] = ph }
            if ph.count == pictures.count, await log.save("runs/m\(Int(Date.now.timeIntervalSince1970 * 1000))", o) { dismiss() } else { busy = false; problem = "Not saved. Your entries are still here." }
        }
    }
}

struct Box: ViewModifier {
    let height: CGFloat
    func body(content: Content) -> some View {
        content.font(.system(size: 16 * U)).padding(.horizontal, 17 * U).padding(.vertical, 13 * U).frame(maxWidth: .infinity, minHeight: height * U, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: 8 * U).strokeBorder(.white.opacity(0.2), lineWidth: 0.9) }.contentShape(Rectangle())
    }
}

/// Hours, minutes and seconds on Apple's wheels.
private struct Clock: View {
    @Binding var sec: Int
    var body: some View {
        HStack(spacing: 0) { wheel("h", 24, sec / 3600) { sec += ($0 - sec / 3600) * 3600 }; wheel("min", 60, sec / 60 % 60) { sec += ($0 - sec / 60 % 60) * 60 }; wheel("s", 60, sec % 60) { sec += $0 - sec % 60 } }.frame(height: 150 * U)
    }
    private func wheel(_ u: String, _ n: Int, _ v: Int, _ set: @escaping (Int) -> Void) -> some View {
        Picker(u, selection: Binding(get: { v }, set: set)) { ForEach(0..<n, id: \.self) { Text("\($0) \(u)").tag($0) } }.pickerStyle(.wheel)
    }
}
