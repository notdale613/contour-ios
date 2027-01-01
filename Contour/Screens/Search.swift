import SwiftUI

/// Finding things in the own log.
struct SearchView: View {
    @EnvironmentObject private var log: Log
    @State private var tab = 0
    @State private var sort = 0
    @State private var text = ""
    @State private var all = false
    @State private var looked = false
    @State private var club: Club?
    @ObservedObject private var host = WebHost.shared

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    HStack(spacing: 8 * U) {
                        Icon("g-search", 18).opacity(0.5)
                        TextField("", text: $text, prompt: Text(tab == 0 ? "Search your activities" : "Search your clubs").foregroundStyle(Color(hex: 0xB4B4B0))).font(.system(size: 16.5 * U)).autocorrectionDisabled()
                        if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dim) }.accessibilityLabel("Clear") }
                    }
                    .pad(.horizontal, 15).frame(height: 44 * U).background(Color.field, in: Capsule()).pad(.horizontal, 8).pad(.vertical, 10).background(.black)
                    if tab == 0 { sorts; activities } else { clubs }
                } header: { Tabs(names: ["Activities", "Clubs"], pick: $tab) }
            }
            .foregroundStyle(.white)
        }
        .background(Color.page).bar("Search").sheet(item: $club) { ClubForm(was: $0) { club = nil } }.scrollDismissesKeyboard(.immediately)
    }

    private var sorts: some View {
        HStack(spacing: 0) {
            ForEach(Array([("Recent", "g-timer"), ("Longest", "g-path"), ("Saved", "g-mark-off")].enumerated()), id: \.offset) { i, x in
                Button { sort = i } label: {
                    VStack(spacing: 5 * U) { Icon(x.1, 25); Text(x.0).font(.u(10.5, .bold)) }.offset(y: -1.7 * U).opacity(sort == i ? 1 : 0.76).wide(.center).frame(height: 60 * U)
                        .overlay(alignment: .bottom) { if sort == i { Rectangle().fill(Color.hot).frame(height: 2 * U) } }
                }
                .buttonStyle(Quiet()).accessibilityAddTraits(sort == i ? .isSelected : [])
            }
        }
        .pad(.horizontal, 24).background(.black).overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5) }
    }

    private var found: [Run] {
        let a = log.runs.filter { r in text.isEmpty || r.words.localizedCaseInsensitiveContains(text) }
        switch sort { case 1: return a.sorted { $0.sec > $1.sec }; case 2: return a.filter { $0.fav || log.saved($0) }; default: return a }
    }

    @ViewBuilder private var activities: some View {
        let list = found, short = !all && text.isEmpty
        HStack { Text("\(list.count) \(list.count == 1 ? "ACTIVITY" : "ACTIVITIES")").font(.u(11, .bold)); Spacer(); if short, list.count > 4 { Button("See All") { withAnimation { all = true } }.buttonStyle(Pill(look: .hot, height: 28, size: 11.4, wide: false)) } }
            .pad(.horizontal, 16).frame(height: 53.4 * U).pad(.bottom, -8)
        if list.isEmpty { Empty(art: "e-find", title: "Nothing found", text: sort == 2 && text.isEmpty ? "Activities you like or bookmark show up here." : "Try another word.") }
        ForEach(short ? Array(list.prefix(4)) : list) { r in
            NavigationLink(value: Stop.run(r.id)) {
                HStack(spacing: 12 * U) {
                    Icon(Art.kind(r.kind), 22).size(40).background(Color.skin, in: Circle())
                    VStack(alignment: .leading, spacing: 3 * U) { Text(r.name).font(.u(14.6)).lineLimit(1).pad(.bottom, 2); Text(mainStats(r).map(\.1).joined(separator: ", ")).font(.u(12.4)).lineLimit(1); Text(Day.when(r.day, r.time)).font(.u(10.8)) }
                    Spacer(minLength: 8)
                    Text("Open").font(.u(11.1, .bold)).foregroundStyle(Color.hot).frame(width: 57 * U, height: 28 * U).overlay { Capsule().strokeBorder(Color.hot.opacity(0.6), lineWidth: 0.9) }
                }
                .pad(.horizontal, 16).frame(height: 78 * U).tappable()
            }
            .buttonStyle(Quiet())
        }
        VStack(spacing: 14 * U) {
            Text("Bring in anything that is missing").font(.u(14.6))
            Button { host.lookNow(); looked = true } label: { HStack(spacing: 8 * U) { Icon("g-share", 17); Text("Check Apple Health") } }.buttonStyle(Pill(look: .fill, height: 34))
            if looked, !host.healthStatus.isEmpty { Text(host.healthStatus).font(.u(12.4)).foregroundStyle(Color.soft).multilineTextAlignment(.center) }
        }
        .pad(.horizontal, 16).pad(.top, 17).pad(.bottom, 14)
    }

    @ViewBuilder private var clubs: some View {
        let list = log.settings.clubs.filter { text.isEmpty || ($0.name + $0.place).localizedCaseInsensitiveContains(text) }
        if list.isEmpty { Empty(art: "e-shoe", title: text.isEmpty ? "No clubs yet" : "Nothing found", text: "Running clubs you add under Groups show up here.") }
        ForEach(list) { c in Button { club = c } label: { ClubRow(club: c).tappable() }.buttonStyle(Quiet()).accessibilityHint("Shows the club") }
    }
}

/// What happened in the log lately.
struct NoticesView: View {
    @EnvironmentObject private var log: Log
    private struct Note: Identifiable { let id, title, text, when, sort: String; let art: String?; let run: String? }
    var body: some View {
        let list = notes
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if list.isEmpty { Empty(art: "e-bars", title: "Nothing new", text: "New workouts, trophies and records are listed here.") }
                ForEach(list) { n in
                    NavigationLink(value: n.run.map(Stop.run) ?? .progress("trophies")) {
                        HStack(alignment: .top, spacing: 12 * U) {
                            if let a = n.art { Icon(a, a.hasPrefix("e-") ? 48 : 40).size(40) } else { Face(size: 40) }
                            VStack(alignment: .leading, spacing: 5.4 * U) {
                                Text(n.title).font(.u(14, .bold)); Text(n.text).font(.u(12.6)).multilineTextAlignment(.leading); Text(n.when).font(.u(12.6))
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.white).pad(.horizontal, 16).pad(.vertical, 12.8).tappable()
                    }
                    .buttonStyle(Quiet())
                }
            }
        }
        .background(.black).navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
    }
    private var notes: [Note] {
        var a = log.runs.prefix(12).map { r in Note(id: r.id, title: "All Done!", text: "Your \(r.word.lowercased()) activity is ready to view.", when: Day.when(r.day, r.time, short: true), sort: r.day + r.time, art: nil, run: r.id) }
        a += log.trophies.prefix(12).map { t in Note(id: t.id, title: t.id.contains("-") ? "Challenge Completed" : "New Trophy", text: "Nice work! \(t.title).", when: Day.nice(t.day), sort: t.day + "24", art: t.art, run: nil) }
        for l in ["1 mile", "5K", "10K"] { if let e = log.efforts(l).first, e.exact { a.append(Note(id: "b" + l, title: "New Record", text: "Your fastest \(l): \(Units.clock(e.sec)).", when: Day.nice(e.run.day), sort: e.run.day + "23", art: "g-medal-gold", run: e.run.id)) } }
        return a.sorted { $0.sort > $1.sort }
    }
}
