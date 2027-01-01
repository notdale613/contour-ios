import SwiftUI

struct YouView: View {
    @EnvironmentObject private var log: Log
    @State private var part = 0
    @State private var look = ActivitiesPart.Look()
    @State private var small = false
    @State private var making = false
    @State private var naming = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { reader in
            ScrollView {
                // Not lazy on purpose: a lazy page guesses its height, and changing the part while scrolled down could end past its end.
                VStack(alignment: .leading, spacing: 0) {
                    header
                    parts.id("parts").zIndex(1).visualEffect { v, g in v.offset(y: max(0, -g.frame(in: .named("page")).minY)) }
                    Group { switch part { case 0: ProgressPart(); case 1: ActivitiesPart(look: $look); case 2: GalleryPart(); default: MorePart() } }
                        .frame(maxWidth: .infinity, minHeight: max(640 * U, UIScreen.main.bounds.height - 200), alignment: .top).background(part == 2 ? Color.page : .clear)
                }
                .foregroundStyle(.white).pad(.bottom, 20).background { if #unavailable(iOS 18.0) { ScrollPlace.reader } }
            }
            .coordinateSpace(name: "page")
            .onChange(of: part) { if small { reader.scrollTo("parts", anchor: .top) } }
            .scrolled { y in let now = y > 44 * U; if now != small { withAnimation(.easeOut(duration: 0.18)) { small = now } } }
            }
            .background(.black).bar(small ? log.shownName : "").stops()
            .sheet(isPresented: $naming) { NameSheet { naming = false }.presentationDetents([.medium]) }
            .fullScreenCover(isPresented: $making) { AddView { making = false } }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { making = true } label: { BarIcon("g-plus", 30) }.accessibilityLabel("Add activity") }
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.search) { BarIcon("g-search", 27.4) }.accessibilityLabel("Search") }
                Gap(place: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Stop.settings) { BarIcon("g-gear") }.accessibilityLabel("Settings") }
            }
        }
    }

    private var header: some View {
        let month = log.sum(Calendar.current.dateInterval(of: .month, for: .now)!.start), year = log.sum(Calendar.current.dateInterval(of: .year, for: .now)!.start)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12 * U) {
                Face(size: 64)
                VStack(alignment: .leading, spacing: 0) { Text(log.shownName).font(.u(19.6, .bold)).frame(height: 26 * U); Text("\(log.runs.count.formatted()) activit\(log.runs.count == 1 ? "y" : "ies")").font(.u(14.6)).frame(height: 27 * U) }
            }
            .pad(.top, 4)
            HStack(spacing: 8 * U) { Tinted("g-flame", 14.6, .hot); Text("\(Text("\(log.streak)").bold()) week streak").font(.u(14.6)) }.frame(height: 23 * U).pad(.top, 10.5)
            HStack(spacing: 8 * U) { Text(Units.far(month.dist) + " this month"); Text("•").font(.u(19)).offset(y: -U); Text(Units.far(year.dist) + " this year") }.font(.u(14.6)).frame(height: 20 * U).pad(.top, 14.5)
            HStack(spacing: 12 * U) {
                Button("Edit profile") { naming = true }.buttonStyle(Pill())
                ShareLink(item: "\(log.shownName) on Contour\n\(log.streak) week streak\n\(Units.far(month.dist)) this month, \(Units.far(year.dist)) this year") { Text("Share profile") }.buttonStyle(Pill())
            }
            .pad(.top, 16)
            Color.clear.frame(height: 8 * U)
        }
        .pad(.horizontal, 16).wide().background(Color.page)
    }

    private var parts: some View {
        HStack(spacing: 0) {
            ForEach(Array([("Progress", "g-progress"), ("Activities", "g-waves"), ("Gallery", "g-grid"), ("More", "g-list")].enumerated()), id: \.offset) { i, x in
                Button { part = i } label: {
                    VStack(spacing: 1.6 * U) { Icon(x.1, x.0 == "Gallery" ? 24.9 : 26).frame(height: 26 * U).opacity(part == i ? 1 : 0.76); Text(x.0).font(.u(10.5, .bold)).foregroundStyle(part == i ? .white : Color(hex: 0xC2C2BD)).frame(height: 14 * U) }
                        .pad(.top, 9.8).frame(width: 81.8 * U, height: 55.4 * U, alignment: .top).overlay(alignment: .bottom) { if part == i { Rectangle().fill(Color.hot).frame(height: 2 * U) } }.tappable()
                }
                .buttonStyle(Quiet()).accessibilityAddTraits(part == i ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .pad(.leading, 24).background(Color.page).overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5) }
    }
}

struct NameSheet: View {
    @EnvironmentObject private var log: Log
    let dismiss: () -> Void
    @State private var leaving = false
    @State private var name = ""
    @State private var failed = false
    var body: some View {
        NavigationStack {
            Form { TextField("Your name", text: $name).textContentType(.name) }
                .navigationTitle("Edit Profile").navigationBarTitleDisplayMode(.inline).once { name = log.settings.name }.interactiveDismissDisabled(name != log.settings.name)
                .alert("Discard your changes?", isPresented: $leaving) { Button("Discard", role: .destructive) { dismiss() }; Button("Keep Editing", role: .cancel) {} }
                .alert("Could not save. Try again.", isPresented: $failed) {}
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if name != log.settings.name { leaving = true } else { dismiss() } } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { if await log.configure(["name": String(name.trimmingCharacters(in: .whitespaces).prefix(40))]) { dismiss() } else { failed = true } } } }
                }
        }
    }
}

// MARK: Progress

private struct ProgressPart: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        VStack(alignment: .leading, spacing: 14 * U) {
            WeeksCard()
            link("streak") { StreakTile() }
            VStack(alignment: .leading, spacing: 0) {
                Icon("g-progress", 17).size(32).background(Color(hex: 0x1B1B1A), in: Circle())
                Text("See what your training says.").font(.u(21.4, .bold)).pad(.top, 25)
                Text("Your own numbers, worked out from every activity you saved.").font(.u(15.2)).lineSpacing(3 * U).foregroundStyle(Color.soft).pad(.top, 15)
            }
            .pad(.vertical, 10)
            link("race") { predictions }
            link("best") { best }
            HStack(spacing: 18 * U) { NavigationLink { GoalsView() } label: { goal }.buttonStyle(Quiet()); link("effort") { effort } }.pad(.horizontal, 3)
            link("log") { week }
            NavigationLink { StatsView() } label: { Text("See all statistics") }.buttonStyle(Pill(look: .fill, height: 48.5, size: 15.4)).pad(.top, 42).pad(.bottom, 14)
            link("month") { month }
            sources.pad(.top, -6)
            HStack {
                Text("Questions about\nyour numbers?").font(.u(14.6)).lineSpacing(2.5 * U); Spacer()
                NavigationLink { HelpView() } label: { Text("Open Help") }.buttonStyle(Pill(look: .hot, height: 33.5, size: 13, wide: false, side: 24))
            }
            .foregroundStyle(.white).pad(.top, 1)
        }
        .pad(.horizontal, 16).pad(.top, 9)
        .background(alignment: .top) {
            // the warm light behind the cards
            RadialGradient(colors: [Color.hot.opacity(0.54), Color.hot.opacity(0.26), .clear], center: .leading, startRadius: 0, endRadius: 130 * U).frame(width: 130 * U, height: 420 * U).scaleEffect(y: 1.5).offset(x: -122 * U, y: 690 * U)
        }
        .clipped()
    }
    private func link(_ what: String, @ViewBuilder _ v: () -> some View) -> some View { NavigationLink(value: Stop.progress(what), label: v).buttonStyle(Quiet()) }

    private var predictions: some View {
        Tile {
            Heading("Performance Predictions", 11.7)
            if log.predict(5000) == nil { Text("Run 4 km or more to see your likely race times.").font(.u(11.7)).foregroundStyle(Color.soft).pad(.top, 10) } else {
                Text("See your projected finish time for your next race.").font(.u(11.7)).foregroundStyle(Color.soft).pad(.top, 9)
                ForEach([(5000.0, "e-r5k"), (10000.0, "e-r10k")], id: \.0) { PredictionRow(m: $0.0, art: $0.1).pad(.top, $0.0 > 5000 ? 6.3 : 11) }
            }
        }
        .overlay(alignment: .bottomTrailing) { Go().padding(12 * U) }
    }
    @ViewBuilder private var best: some View {
        let n = ["5K", "1 mile", "1 km", "400 m"].first { !log.efforts($0).isEmpty }, list = n.map { Array(log.efforts($0).prefix(2)) } ?? []
        Tile {
            Heading("Best Efforts", 11.7)
            if list.isEmpty { Text("Your fastest mile, 5K and more show up here after a run.").font(.u(11.7)).foregroundStyle(Color.soft).pad(.top, 10) }
            ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                HStack(spacing: 12 * U) {
                    Icon(i == 0 ? "g-medal-gold" : "g-medal-silver", 40)
                    VStack(alignment: .leading, spacing: 2 * U) { Text(i == 0 ? "\(n ?? "") PR" : "2nd-fastest \(n ?? "")").font(.u(14.6)); Text(Day.nice(e.run.day)).font(.u(10.8)).foregroundStyle(Color.soft) }
                    Spacer(); Text((e.exact ? "" : "~") + Units.clock(e.sec)).font(.u(14.6)).monospacedDigit()
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(i == 0 ? "\(n ?? "") PR" : "2nd-fastest \(n ?? "")"), \(Day.nice(e.run.day)), \(e.exact ? "" : "about ")\(Units.clock(e.sec))")
                .pad(.trailing, 24).pad(.top, i == 0 ? 20.5 : 23)
            }
        }
        .overlay(alignment: .bottomTrailing) { Go().padding(12 * U) }
    }
    private var goal: some View {
        let s = log.settings, w = log.week(Day.monday(.now)).filter { $0.kind == "run" }, far = w.reduce(0) { $0 + $1.dist }
        let part = s.weekRuns > 0 ? Double(w.count) / Double(s.weekRuns) : s.week > 0 ? far / s.week : 0
        return Tile {
            Heading("Goals", 11.7)
            Ring(part: min(1, part), pieces: s.weekRuns > 1 && s.weekRuns < 9 ? s.weekRuns : 1).size(38).pad(.top, 19)
            Text("Weekly Goal").font(.u(14.6)).foregroundStyle(Color.soft).pad(.top, 13)
            Text(s.weekRuns > 0 ? "\(w.count)/\(s.weekRuns) runs" : s.week > 0 ? Units.far(far) + " of " + Units.far(s.week) : "Tap to set one").font(.u(10.8)).foregroundStyle(Color.dim).pad(.top, 5)
            Spacer(minLength: 0)
        }
        .frame(height: 171 * U).background(Color.page, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous)).overlay(alignment: .bottomTrailing) { Go().padding(12 * U) }
    }
    private var effort: some View {
        let m = Day.monday(.now), b = Day.add(m, -7), now = log.week(m).reduce(0) { $0 + log.load($1) }, was = log.week(b).reduce(0) { $0 + log.load($1) }
        return Tile {
            Heading("Relative Effort", 11.7)
            Text("\(Int(now.rounded()))").font(.u(14.6, .bold)).foregroundStyle(Color(hex: 0xD01F4B)).pad(.top, 17); Text(Day.span(m)).font(.u(10.4)).pad(.top, 7)
            Text("\(Int(was.rounded()))").font(.u(14.6, .bold)).foregroundStyle(Color(hex: 0x7A35B8)).pad(.top, 16); Text(Day.span(b)).font(.u(10.4)).foregroundStyle(Color.dim).pad(.top, 7)
            Spacer(minLength: 0)
        }
        .frame(height: 171 * U).background(Color.page, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous)).overlay(alignment: .bottomTrailing) { Go().padding(12 * U) }
    }
    private var week: some View {
        let m = Day.monday(.now), all = log.week(m), secs = (0..<7).map { i in all.filter { $0.day == Day.text(Day.add(m, i)) }.reduce(0) { $0 + $1.sec } }
        return Tile {
            Heading("Training Log", 11.7)
            HStack { Text(Day.span(m)); Spacer(); Text(Units.hours(secs.reduce(0, +))) }.font(.u(10.4)).pad(.top, 18)
            Bubbles(secs: secs).pad(.top, 24.8).pad(.bottom, -4.3)
        }
        .overlay(alignment: .bottomTrailing) { Go().padding(12 * U) }
    }
    private var month: some View {
        let m = Day.monday(.now), secs = (0..<8).map { i in log.week(Day.add(m, -7 * (7 - i))).reduce(0) { $0 + $1.sec } }, top = max(secs.max() ?? 1, 1)
        return Tile {
            HStack { Heading("Month In Sport"); Spacer(); Go() }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5.5 * U) { Text(Date.now.formatted(.dateTime.month(.wide))).font(.u(26.9, .bold)).frame(height: 31 * U); Text(Date.now.formatted(.dateTime.year())).font(.u(21.4)).foregroundStyle(Color(hex: 0xC4C4BF)).frame(height: 25 * U) }.pad(.bottom, 3.6)
                Spacer()
                HStack(alignment: .bottom, spacing: 4 * U) { ForEach(0..<8, id: \.self) { i in Capsule().fill(i == 7 ? Color.hot : Color.hot.opacity(0.3)).frame(width: 4 * U, height: pt(max(4.0, 50.0 * secs[i] / top))) } }
                    .pad(.trailing, 10.5).pad(.bottom, 8.4).frame(width: 112 * U, height: 73 * U, alignment: .bottomTrailing)
                    // two sheets, of the lower one only the edge shows
                    .background { sheet(0.09) }.background { sheet(0.07).pad(.horizontal, 6).offset(y: 8 * U) }
                    .pad(.trailing, 6.4).pad(.bottom, 12)
            }
            .pad(.top, 17)
        }
    }
    private func sheet(_ edge: Double) -> some View { RoundedRectangle(cornerRadius: 8 * U).fill(Color.page).strokeBorder(.white.opacity(edge), lineWidth: 1) }
    private var sources: some View {
        let from = Day.text(Day.add(.now, -30)), recent = log.runs.filter { $0.day > from }, names = Dictionary(grouping: recent) { $0.from.isEmpty ? "Typed in" : $0.from }.mapValues { $0.map(\.day).max() ?? "" }.sorted { $0.value > $1.value }.prefix(4)
        return Tile {
            Heading("Data Sources")
            Text("Active sources from the last 30 days").font(.u(12.4)).foregroundStyle(Color.soft).pad(.top, 12).pad(.bottom, 15.5)
            ForEach(Array(names), id: \.key) { n in
                let d = Calendar.current.dateComponents([.day], from: Day.date(n.value), to: Calendar.current.startOfDay(for: .now)).day ?? 0
                Source(icon: n.key == "Typed in" ? "g-pen" : "g-dev", title: n.key, text: d < 1 ? "Last used today" : d < 2 ? "Last used yesterday" : "Last used \(d) days ago", go: false)
            }
            NavigationLink { DevicesView() } label: { Source(icon: "g-link", title: "Connect Apple Health", text: "Workouts come in by themselves") }.buttonStyle(Quiet())
            NavigationLink(value: Stop.claude) { Source(icon: "g-blocks", title: "Connect to Claude", text: "Chat about your own activities and training") }.buttonStyle(Quiet())
            NavigationLink { DevicesView() } label: { Text("Manage Apps & Devices").font(.u(12.3, .bold)).foregroundStyle(Color.hot).frame(height: 44 * U) }.padding(.vertical, -9 * U).wide(.trailing).pad(.trailing, 8.9).pad(.top, 11)
        }
    }
}

/// The weekly goal, one piece for every run.
private struct Ring: View {
    let part: Double, pieces: Int
    var body: some View {
        let gap = pieces > 1 ? 0.035 : 0, one = 1 / Double(pieces)
        ZStack {
            ForEach(0..<pieces, id: \.self) { i in
                let a = Double(i) * one + gap / 2, b = Double(i + 1) * one - gap / 2, end = min(b, max(a, part))
                Circle().trim(from: a, to: b).stroke(Color(hex: 0x3A3A38), lineWidth: 2.4 * U)
                if end > a { Circle().trim(from: a, to: end).stroke(Color.good, lineWidth: 2.4 * U) }
            }
            .rotationEffect(.degrees(-90))
            Icon("g-walk", 18)
        }
    }
}

struct Source: View {
    let icon: String, title: String, text: String
    var go = true
    var body: some View {
        HStack(spacing: 16 * U) {
            Icon(icon, 25).size(32).offset(x: 3.8 * U); VStack(alignment: .leading, spacing: 3 * U) { Text(title).font(.u(12.6)); Text(text).font(.u(11)).foregroundStyle(Color.soft).multilineTextAlignment(.leading) }
            Spacer(minLength: 4); if go { Go().pad(.trailing, 7) }
        }
        .pad(.vertical, 17).frame(minHeight: 65 * U).tappable()
    }
}

struct PredictionRow: View {
    let m: Double, art: String
    @EnvironmentObject private var log: Log
    var body: some View {
        if let s = log.predict(m) {
            let was = log.predict(m, before: Day.add(.now, -30)), d = was.map { Int(($0 - s).rounded()) } ?? 0
            HStack(spacing: 9 * U) {
                Icon(art, 43)
                VStack(alignment: .leading, spacing: 0) { Text(Units.clock(s)).font(.u(17, .bold)).frame(height: 22 * U); Text(Units.pace(s, m)).font(.u(12.3)).foregroundStyle(Color.soft).frame(height: 19 * U).pad(.top, 1.4) }
                Spacer()
                if d != 0 {
                    HStack(spacing: 4 * U) { Wedge().rotation(.degrees(d > 0 ? 0 : 180)).size(9.4, 6.5); Text(Units.clock(Double(abs(d)))).font(.u(11.4, .bold)).foregroundStyle(.white) }
                        .foregroundStyle(d > 0 ? Color.good : .orange).pad(.horizontal, 5).frame(height: 19 * U).background((d > 0 ? Color(hex: 0x2C5313) : Color(hex: 0x5C3A10)), in: RoundedRectangle(cornerRadius: 2 * U))
                        .accessibilityLabel("\(Units.clock(Double(abs(d)))) \(d > 0 ? "faster" : "slower") than 30 days ago")
                }
            }
            .pad(.trailing, 24)
        }
    }
}

/// A flat triangle that points down.
private struct Wedge: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath(); return p }
}

struct Bubbles: View {
    let secs: [Double]
    var body: some View {
        let top = max(secs.max() ?? 0, 3600)
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let w: CGFloat = secs[i] > 0 ? CGFloat(max(12.0, 50.0 * (secs[i] / top).squareRoot())) : 0
                VStack(spacing: 7 * U) {
                    Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(.u(11)).frame(height: 15 * U)
                    ZStack { if w > 0 { Circle().fill(LinearGradient(colors: [Color(hex: 0x6FA74D), Color(hex: 0x35552A)], startPoint: .top, endPoint: .bottom)).size(w); if w > 27 { Text(Units.hours(secs[i])).font(.u(8.6)).foregroundStyle(.black.opacity(0.75)) } } }.frame(height: 52 * U)
                }
                .frame(width: 24 * U).accessibilityElement(children: .ignore).accessibilityLabel(secs[i] > 0 ? Units.hours(secs[i]) : "Rest day")
                if i < 6 { Spacer(minLength: 0) }
            }
        }
    }
}

struct StreakTile: View {
    var opens = true
    @EnvironmentObject private var log: Log
    var body: some View {
        let c = Calendar.current, first = c.dateInterval(of: .month, for: .now)!.start, n = c.range(of: .day, in: .month, for: .now)!.count, lead = (c.component(.weekday, from: first) + 5) % 7, days = Set(log.runs.map(\.day))
        Tile {
            HStack(spacing: 6 * U) { Heading("Streak"); Spacer(); Text("This month").font(.u(11)).foregroundStyle(Color.dim); if opens { Go() } }
            HStack(alignment: .top) {
                VStack(spacing: 0) { Tinted("g-flame", 61, .hot).size(63).overlay { Text("\(log.streak)").font(.u(19, .bold)).foregroundStyle(Color(hex: 0x141414)).offset(y: 11 * U) }; Text(log.streak == 1 ? "Week" : "Weeks").font(.u(16.6, .bold)).foregroundStyle(Color.hot) }.pad(.leading, 18).pad(.top, 11)
                Spacer()
                // not a lazy grid: inside the lazy page it could measure itself for ever
                VStack(spacing: 8 * U) { ForEach(0..<((lead + n + 6) / 7), id: \.self) { row in HStack(spacing: 8 * U) {
                    ForEach(row * 7..<row * 7 + 7, id: \.self) { i in Circle().fill(i < lead || i >= lead + n ? .clear : days.contains(Day.text(Day.add(first, i - lead))) ? .white : Color(hex: 0x242422)).size(10) }
                } } }
                .frame(width: 118 * U).pad(.top, 15).pad(.trailing, 3)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 163 * U).background(Color.page, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous)).accessibilityElement(children: .ignore).accessibilityLabel("\(log.streak) week streak")
    }
}

/// This week and the last twelve, for each kind of activity.
private struct WeeksCard: View {
    @EnvironmentObject private var log: Log
    @State private var kind = "run"
    @State private var at = 11
    private let kinds = [("", "All Sports", "g-seal"), ("walk", "Walk", "g-walk"), ("run", "Run", "g-run"), ("strength", "Weight Training", "g-strength"), ("hike", "Hike", "g-hike"), ("ride", "Ride", "g-bike"), ("swim", "Swim", "g-swim")]
    private struct Sum { let start: Date; let dist, sec, climb: Double; let n: Int }

    var body: some View {
        let monday = Day.monday(.now)
        let w = (0..<12).map { i -> Sum in let a = Day.add(monday, -7 * (11 - i)), r = log.week(a).filter { kind.isEmpty || $0.kind == kind }; return Sum(start: a, dist: r.reduce(0) { $0 + $1.dist }, sec: r.reduce(0) { $0 + $1.sec }, climb: r.reduce(0) { $0 + ($1.elev ?? 0) }, n: r.count) }
        let far = kind != "strength" && kind != "", s = w[at]
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { p in
                ScrollView(.horizontal) {
                    HStack(spacing: 8 * U) {
                        ForEach(kinds.filter { k in k.0.isEmpty || ["run", "walk", "strength"].contains(k.0) || log.runs.contains { $0.kind == k.0 } }, id: \.0) { k, n, i in
                            Button { kind = k; at = 11 } label: {
                                HStack(spacing: 7 * U) { Icon(k == "run" && kind == k ? "g-run-on" : k == "walk" && kind == k ? "g-walk-on" : k == "strength" && kind == k ? "g-strength-on" : i, 18); Text(n).font(.u(12)) }
                                    .foregroundStyle(kind == k ? Color.hot : .white).pad(.horizontal, 11).frame(height: 32 * U).overlay { Capsule().strokeBorder(kind == k ? Color.hot : .white.opacity(0.24), lineWidth: 1) }.contentShape(Capsule())
                            }
                            .buttonStyle(Quiet()).id(k).accessibilityAddTraits(kind == k ? .isSelected : [])
                        }
                    }
                    .pad(.horizontal, 16)
                }
                .scrollIndicators(.hidden).onAppear { p.scrollTo("run", anchor: .center) }
            }
            .pad(.top, 15.6)
            VStack(alignment: .leading, spacing: 0) {
                Text(at == 11 ? "This week" : Day.span(s.start)).font(.u(16.8, .bold)).frame(height: 21 * U).pad(.top, 20.4)
                HStack(spacing: 24.6 * U) { if far { Num(name: "Distance", value: Units.distance(s.dist)) }; Num(name: "Time", value: Units.hours(s.sec)); if far { Num(name: "Elev Gain", value: Units.climb(s.climb)) } else { Num(name: "Activities", value: "\(s.n)") } }.pad(.top, 12.4)
                Text("Past 12 weeks").font(.u(11)).frame(height: 15 * U).pad(.top, 18)
                WeeksChart(values: w.map { far ? $0.dist / Units.length : $0.sec / 3600 }, starts: w.map(\.start), unit: far ? Units.short : "h", at: $at).frame(height: 140 * U).pad(.top, 13.4)
                NavigationLink(value: Stop.progress("weeks")) { Text("See more of your progress") }.buttonStyle(Pill()).overlay { Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.9) }.pad(.top, 3.9)
            }
            .pad(.horizontal, 16)
        }
        .pad(.bottom, 20).background(Color.page, in: RoundedRectangle(cornerRadius: 14 * U, style: .continuous)).clipShape(RoundedRectangle(cornerRadius: 14 * U, style: .continuous))
    }
}

struct WeeksChart: View {
    let values: [Double], starts: [Date], unit: String
    @Binding var at: Int
    /// A round number at the top with a round half.
    private var top: Double { let m = values.max() ?? 0; return [2, 4, 6, 8, 12, 16, 20, 24, 30, 40, 50, 60, 80, 100, 120, 160, 200, 300, 400].first { $0 >= m } ?? m }
    var body: some View {
        GeometryReader { g in
            let w = 269 * U, h = 111 * U, y0 = 2 * U, n = max(values.count - 1, 1)
            let p: [CGPoint] = values.indices.map { i in place(i, w, h, y0, n) }
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle().fill(Color(hex: 0x2E2E2C)).frame(width: w, height: 0.7).offset(y: y0 + h * CGFloat(i) / 2)
                    Text("\((top * Double(2 - i) / 2).formatted(.number.precision(.fractionLength(0...1)))) \(unit)").font(.u(11)).frame(height: 14 * U).offset(x: 285 * U, y: y0 + h * CGFloat(i) / 2 - 7 * U)
                }
                Path { q in guard let a = p.first, let b = p.last else { return }; q.move(to: CGPoint(x: a.x, y: y0 + h)); p.forEach { q.addLine(to: $0) }; q.addLine(to: CGPoint(x: b.x, y: y0 + h)) }
                    .fill(LinearGradient(colors: [Color.hot.opacity(0.42), Color.hot.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.81)))
                Path { q in q.addLines(p) }.stroke(Color.hot, style: StrokeStyle(lineWidth: 2.2 * U, lineJoin: .round))
                if p.indices.contains(at) {
                    Rectangle().fill(.white).frame(width: 2 * U, height: h).offset(x: p[at].x - U, y: y0)
                    Circle().fill(Color.hot.opacity(0.35)).size(18).position(p[at])
                }
                ForEach(p.indices, id: \.self) { i in Circle().fill(i == at ? Color.hot : Color.page).stroke(Color.hot, lineWidth: 1.8 * U).size(7).position(p[i]) }
                ForEach(starts.indices.dropFirst().filter { !Calendar.current.isDate(starts[$0], equalTo: Day.add(starts[$0], 6), toGranularity: .month) }, id: \.self) { i in
                    Text(Day.add(starts[i], 6).formatted(.dateTime.month(.abbreviated)).uppercased()).font(.u(11)).fixedSize().position(x: min(max(p[i].x + 2 * U, 12 * U), w - 6 * U), y: y0 + h + 16 * U)
                }
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { at = near($0.location.x, w, n) })
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { if abs($0.translation.width) > abs($0.translation.height) { at = near($0.location.x, w, n) } })
            .sensoryFeedback(.selection, trigger: at)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Past 12 weeks").accessibilityValue("\(values[safe: at]?.formatted(.number.precision(.fractionLength(0...1))) ?? "") \(unit)")
        .accessibilityAdjustableAction { at = min(max(at + ($0 == .increment ? 1 : -1), 0), values.count - 1) }
    }
    private func place(_ i: Int, _ w: CGFloat, _ h: CGFloat, _ y0: CGFloat, _ n: Int) -> CGPoint {
        let part = CGFloat(values[i] / top)
        return CGPoint(x: w * CGFloat(i) / CGFloat(n), y: y0 + h * (1 - part))
    }
    private func near(_ x: CGFloat, _ w: CGFloat, _ n: Int) -> Int { min(max(Int((x / w * CGFloat(n)).rounded()), 0), n) }
}

// MARK: Activities

struct ActivitiesPart: View {
    @EnvironmentObject private var log: Log
    /// What was searched for stays when the owner looks at another part.
    struct Look { var text = "", kind = "", shown = 15 }
    @Binding var look: Look
    private var text: String { look.text }
    private var kind: String { look.kind }
    private var shown: Int { look.shown }
    var body: some View {
        let list = log.runs.filter { r in (kind.isEmpty || r.kind == kind) && (text.isEmpty || r.words.localizedCaseInsensitiveContains(text)) }
        LazyVStack(spacing: 0) {
            HStack(spacing: 8 * U) {
                Icon("g-search", 18).opacity(0.5)
                TextField("", text: $look.text, prompt: Text("Search and filter your activities").foregroundStyle(Color(hex: 0xB4B4B0))).font(.system(size: 16 * U)).autocorrectionDisabled()
                Menu { Picker("Kind", selection: $look.kind) { Text("Everything").tag(""); ForEach(AddView.kinds, id: \.0) { Text($0.1).tag($0.0) } } } label: { Image(systemName: kind.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill").foregroundStyle(kind.isEmpty ? .white : Color.hot).size(38) }.accessibilityLabel("Filter")
            }
            .pad(.leading, 15).pad(.trailing, 4).frame(height: 44 * U).background(Color.field, in: RoundedRectangle(cornerRadius: 13 * U)).pad(.horizontal, 8).pad(.vertical, 8).background(Color.page).pad(.bottom, 3)
            if log.loaded, list.isEmpty { Empty(art: "e-find", title: log.runs.isEmpty ? "No activities yet" : "Nothing found", text: log.runs.isEmpty ? "Workouts from Apple Health appear here by themselves." : "Try another word or filter.") }
            ForEach(list.prefix(shown)) { r in FeedCard(run: r, stamp: log.stamp).onAppear { if r.id == list.prefix(shown).last?.id, shown < list.count { look.shown += 15 } } }
        }
    }
}

// MARK: Gallery

private struct GalleryPart: View {
    @EnvironmentObject private var log: Log
    private struct Item: Identifiable { let id: String, run: String }
    var body: some View {
        let all = log.runs.flatMap { r in r.photos.map { Item(id: $0, run: r.id) } }
        if all.isEmpty { Empty(art: "e-find", title: "No photos yet", text: "Photos you add to an activity show up here.") }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1.5), count: 3), spacing: 1.5) {
            ForEach(all) { i in
                NavigationLink(value: Stop.run(i.run)) { Color.clear.aspectRatio(1, contentMode: .fit).overlay { Shot(id: i.id, small: true) }.clipped().tappable() }.buttonStyle(Quiet())
            }
        }
    }
}

// MARK: More

struct MorePart: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        let t = log.trophies, ch = log.challenges, s = log.settings, shoe = s.shoes.first { $0.id == s.shoe }, year = log.sum(Calendar.current.dateInterval(of: .year, for: .now)!.start)
        VStack(alignment: .leading, spacing: 0) {
            Band {
                NavigationLink { StatsView() } label: { row("g-stats", "Statistics", "This year: " + Units.distance(year.dist, 1)) }
                NavigationLink { PlanView() } label: { row("g-plan", "Training Plan", log.plan.first { $0.day >= Day.text(.now) }.map { "Next: " + $0.title } ?? "—") }
                NavigationLink { ShoesView() } label: { row("g-walk", "Gear", shoe.map { $0.name + ", " + Units.far(log.worn($0)) } ?? "—") }
            }
            Band {
                head("Challenges", ch.count)
                if ch.isEmpty { none("They start with your first activity this month.") }
                ScrollView(.horizontal) { HStack(spacing: 10 * U) { ForEach(ch) { ChallengeCard(item: $0).frame(width: 331 * U) } }.pad(.horizontal, 16).scrollTargetLayout() }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).pad(.bottom, 14)
            }
            Band {
                head("Trophy Case", t.count)
                if t.isEmpty { none("Your first trophy comes with your first activity.") } else {
                    NavigationLink(value: Stop.progress("trophies")) { HStack(alignment: .top, spacing: 0) { ForEach(t.prefix(4)) { TrophyView(item: $0).wide(.center) } }.pad(.horizontal, 20).pad(.top, 5.5).tappable() }
                    NavigationLink(value: Stop.progress("trophies")) { HStack { Text("All trophies").font(.u(14.6)); Spacer(); Go() }.pad(.horizontal, 16).frame(height: 62 * U).tappable() }.pad(.top, 18.5)
                }
            }
            Band { NavigationLink { HealthView() } label: { row("g-heart-off", "Health", "Heart, sleep and fitness") } }
        }
        .buttonStyle(Quiet())
    }
    private func row(_ i: String, _ a: String, _ b: String) -> some View {
        HStack(spacing: 11.6 * U) { Icon(i, 25); VStack(alignment: .leading, spacing: 2.5 * U) { Text(a).font(.u(14.8)).frame(height: 20 * U); Text(b).font(.u(12.4)).foregroundStyle(Color.soft).lineLimit(1).frame(height: 18 * U) }; Spacer(minLength: 4); Go() }.pad(.horizontal, 16).frame(height: 64 * U).tappable()
    }
    private func head(_ a: String, _ n: Int) -> some View { HStack { Text(a).font(.u(19, .bold)); Spacer(); Text("\(n)").font(.u(15.6)).foregroundStyle(Color.soft) }.offset(y: -3 * U).pad(.horizontal, 16).frame(height: 64 * U) }
    private func none(_ t: String) -> some View { Text(t).font(.u(13)).foregroundStyle(Color.dim).pad(.horizontal, 16).pad(.bottom, 16) }
}

struct TrophyView: View {
    let item: Trophy
    var body: some View { VStack(spacing: 10 * U) { Badge(item.art); Text(item.label).font(.u(12.6)).multilineTextAlignment(.center).frame(width: 76 * U, height: 36 * U, alignment: .top) }.accessibilityElement(children: .combine) }
}

/// A trophy or challenge badge. The eight sided ones have more air around them in the picture.
struct Badge: View {
    let art: String
    init(_ art: String) { self.art = art }
    var body: some View { Icon(art, art.hasPrefix("e-c") ? 72.8 : 67.3).size(64) }
}
