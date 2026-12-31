import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var log: Log
    @ObservedObject private var host = WebHost.shared
    @State private var shown = 15

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    WeekCard()
                    if log.runs.isEmpty { empty } else {
                        ForEach(log.runs.prefix(shown)) { r in
                            FeedCard(run: r).onAppear { if r.id == log.runs.prefix(shown).last?.id, shown < log.runs.count { shown += 15 } }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 20)
            }
            .background(Color.black)
            .navigationTitle("Home")
            .navigationDestination(for: Run.self) { ActivityView(id: $0.id) }
            .refreshable { host.lookNow(); try? await Task.sleep(for: .seconds(1)) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { NavigationLink { WebPage(hash: "add", title: "Add activity") } label: { Label("Add activity", systemImage: "plus") } }
                ToolbarItem(placement: .topBarTrailing) { NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape.fill") } }
            }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No activities yet", systemImage: "figure.run")
        } description: {
            Text(host.healthStatus.isEmpty ? "Workouts from Apple Health appear here by themselves." : host.healthStatus)
        } actions: { Button("Check Apple Health") { host.lookNow() }.modifier(MainButton()) }
        .padding(.top, 60)
    }
}

private struct WeekCard: View {
    @EnvironmentObject private var log: Log
    var body: some View {
        let s = log.sum(Day.monday(.now)), last = log.sum(Day.add(Day.monday(.now), -7), Day.monday(.now))
        Card {
            HStack {
                Text("This week").font(.headline)
                Spacer()
                if days > 0 { Text("\(days) days to race day").font(.subheadline.weight(.semibold)).foregroundStyle(Color.contour) }
            }
            HStack {
                Stat(name: "Distance", value: Units.distance(s.dist), big: true)
                Stat(name: "Time", value: Units.hours(s.sec), big: true)
                Stat(name: "Runs", value: "\(s.n)", big: true)
            }
            Text("Last week: \(Units.distance(last.dist)) in \(last.n) \(last.n == 1 ? "run" : "runs")").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private var days: Int {
        guard !log.settings.race.isEmpty else { return 0 }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Day.date(log.settings.race)).day ?? 0
    }
}

private struct FeedCard: View {
    let run: Run
    @EnvironmentObject private var log: Log
    var body: some View {
        Card {
            NavigationLink(value: run) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: run.symbol).font(.headline).foregroundStyle(Color.contour)
                        Text(run.when).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(run.name).font(.title3.weight(.bold)).multilineTextAlignment(.leading)
                    StatRow(run: run)
                    if !run.muscles.isEmpty { Text(run.muscles.joined(separator: ", ").capitalized).font(.subheadline).foregroundStyle(.secondary) }
                    if !run.line.isEmpty { RoutePicture(run: run) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack {
                Button { Task { _ = await log.edit(run.id, ["fav": run.fav ? NSNull() : 1]) } } label: { Label("Like", systemImage: run.fav ? "hand.thumbsup.fill" : "hand.thumbsup").labelStyle(.iconOnly) }
                    .foregroundStyle(run.fav ? Color.contour : .secondary).sensoryFeedback(.selection, trigger: run.fav)
                Spacer()
                ShareLink(item: summary) { Label("Share", systemImage: "square.and.arrow.up").labelStyle(.iconOnly) }.foregroundStyle(.secondary)
            }
            .font(.title3).buttonStyle(.borderless)
        }
    }
    private var summary: String { ([run.name, run.when] + mainStats(run).map { $0.0 + ": " + $0.1 }).joined(separator: "\n") }
}

/// Every activity, newest first, with a search bar.
struct ActivityList: View {
    @EnvironmentObject private var log: Log
    @Binding var search: String
    @Binding var kind: String

    var body: some View {
        let list = found
        if list.isEmpty {
            if search.isEmpty { ContentUnavailableView("No activities", systemImage: "figure.run") } else { ContentUnavailableView.search(text: search) }
        }
        ForEach(list) { r in NavigationLink(value: r) { RunRow(run: r) } }
    }
    private var found: [Run] {
        log.runs.filter { r in
            (kind.isEmpty || r.kind == kind) && (search.isEmpty || (r.name + " " + r.notes + " " + r.when + " " + r.kind).localizedCaseInsensitiveContains(search))
        }
    }
}
