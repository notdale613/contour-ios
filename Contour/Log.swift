import CoreLocation
import SwiftUI
import UIKit

/// One activity, read from the document the shared code saved.
struct Run: Identifiable, Hashable, Sendable {
    var id = "", day = "", time = "", kind = "other", title = "", notes = "", from = "", line = "", shoe = ""
    var sec = 0.0, dist = 0.0
    var hr, max, elev, cal, pow, cad, steps, temp: Double?
    var fav = false, keep = false
    var muscles: [String] = []
    var photos: [String] = []
    var best: [String: Double] = [:]
    /// Seconds at each heart rate, starting at `beatFrom`.
    var beatFrom = 0, beats: [Double] = []
    /// What the owner marked it as, and how hard it felt from 1 to 10.
    var mark = "", felt = 0

    init?(id: String, _ o: [String: Any]) {
        guard let day = o["day"] as? String, let kind = o["kind"] as? String else { return nil }
        func n(_ k: String) -> Double? { (o[k] as? NSNumber).map(\.doubleValue).flatMap { $0 > 0 ? $0 : nil } }
        func s(_ k: String) -> String { o[k] as? String ?? "" }
        self.id = id; self.day = day; self.kind = kind
        time = s("time"); title = s("title"); notes = s("notes"); from = s("from"); line = s("line"); shoe = s("shoe")
        sec = n("sec") ?? 0; dist = n("dist") ?? 0
        hr = n("hr"); max = n("max"); elev = n("elev"); cal = n("cal"); pow = n("pow"); cad = n("cad"); steps = n("steps")
        temp = (o["temp"] as? NSNumber)?.doubleValue
        fav = (o["fav"] as? NSNumber)?.boolValue ?? false; keep = (o["keep"] as? NSNumber)?.boolValue ?? false
        muscles = o["mus"] as? [String] ?? []
        photos = o["ph"] as? [String] ?? []
        mark = s("tag"); felt = Int(n("rpe") ?? 0)
        best = (o["best"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
        if let h = o["hz"] as? [String: Any] { beatFrom = (h["a"] as? NSNumber)?.intValue ?? 0; beats = (h["s"] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? 0 } }
    }

    var name: String {
        if !title.isEmpty { return title }
        guard let h = Int(time.prefix(2)) else { return word }
        return (h < 12 ? "Morning " : h < 17 ? "Afternoon " : h < 21 ? "Evening " : "Night ") + word
    }
    var word: String {
        ["run": "Run", "walk": "Walk", "hike": "Hike", "ride": "Ride", "swim": "Swim", "soccer": "Soccer", "strength": "Weight Training"][kind] ?? "Workout"
    }
    /// What searching looks through.
    @MainActor var words: String {
        let key = [name, notes, day, time, kind].joined(separator: "|")
        if let k = Self.kept[id], k.key == key { return k.text }
        let t = [name, notes, when, kind, word].joined(separator: " "); Self.kept[id] = (key, t); return t
    }
    @MainActor private static var kept: [String: (key: String, text: String)] = [:]
    var symbol: String {
        ["run": "figure.run", "walk": "figure.walk", "hike": "figure.hiking", "ride": "figure.outdoor.cycle", "swim": "figure.pool.swim", "soccer": "figure.soccer", "strength": "figure.strengthtraining.traditional"][kind] ?? "figure.mixed.cardio"
    }
    var onFoot: Bool { ["run", "walk", "hike"].contains(kind) }
    var date: Date { Day.date(day) }
    var when: String { date.formatted(.dateTime.weekday(.wide).month().day()) + (time.isEmpty ? "" : " at " + clockTime) }
    private var clockTime: String {
        let p = time.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2, let d = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: date) else { return time }
        return d.formatted(date: .omitted, time: .shortened)
    }
    var path: [CLLocationCoordinate2D] {
        line.split(separator: " ").compactMap { p in
            let q = p.split(separator: ",").compactMap { Double($0) }
            return q.count > 1 ? CLLocationCoordinate2D(latitude: q[0], longitude: q[1]) : nil
        }
    }
}

/// What was recorded during one activity.
struct Track: Decodable, Sendable {
    struct Lap: Decodable, Sendable { var sec: Double?, dist: Double?, hr: Double? }
    var t: [Double?] = []
    var d, h, e, w, c, m, la, lo: [Double?]?
    var laps: [Lap]?
    var seconds: [Double] { t.map { $0 ?? 0 } }
    var metres: [Double]? { d.map { $0.map { $0 ?? 0 } } }

    struct Split: Identifiable, Sendable { let id: Int, length, sec: Double, hr: Double?, climb: Double? }
    /// The same cut the shared code makes (splits in web/core.js).
    func splits(_ len: Double) -> [Split] {
        guard let d = metres, d.count > 2, d.count == t.count, let tot = d.last else { return [] }
        let moving = m?.map { $0 ?? 0 } ?? [], T = moving.count == d.count && (moving.last ?? 0) > 0 ? moving : seconds, n = d.count
        var out: [Split] = [], from = (t: T[0], i: 0), x = 0.0, i = 1
        while x < tot - len * 0.05 {
            let end = Swift.min(tot, x + len)
            while i < n - 1, d[i] < end { i += 1 }
            let s = d[i] - d[i - 1], f = s > 0 ? Swift.min(1, Swift.max(0, (end - d[i - 1]) / s)) : 1, at = T[i - 1] + f * (T[i] - T[i - 1])
            let hs = (h ?? []).count == n ? h![from.i...i].compactMap { $0 }.filter { $0 > 0 } : []
            let net: Double? = (e ?? []).count == n ? e![i].flatMap { b in e![from.i].map { b - $0 } } : nil
            out.append(Split(id: out.count + 1, length: end - x, sec: at - from.t, hr: hs.isEmpty ? nil : hs.reduce(0, +) / Double(hs.count), climb: net))
            from = (at, i); x += len
        }
        return out
    }
}

struct HealthDay: Identifiable, Equatable, Sendable { let id: String; var sleep, rhr, hrv, vo2: Double?; var date: Date { Day.date(id) } }
struct Planned: Identifiable, Equatable, Sendable { let id, day, title, note: String; let dist: Double; let auto: Bool; var date: Date { Day.date(day) }
    /// The title in the unit in use now. One the owner wrote stays as it is.
    @MainActor var name: String { auto || !note.isEmpty ? Units.words(title) : title }
}
struct Shoe: Identifiable, Equatable, Sendable { let id, name, since: String; let start: Double; let gone: Bool }
struct Club: Identifiable, Equatable, Sendable { let id, name, place, link: String }
struct Event: Identifiable, Hashable, Sendable {
    var id = "", type = "race", name = "", day = "", time = "", place = "", by = "", link = ""
    var dist = 0.0, weekly = false, saved = true
    var date: Date { Day.date(day) }
}
/// A note the owner wrote for the feed.
struct Post: Identifiable, Hashable, Sendable { let id, day, time, text: String; let photos: [String]; let talk: Bool }
struct Remark: Identifiable, Hashable, Sendable { let id: String, text: String, at: Date }
struct Settings: Equatable, Sendable {
    var name = "", metric = false, race = "", goal = 0.0, zones: [Double] = [120, 145, 160, 175]
    var max = 190.0, rest = 60.0, raceDist = 42195.0, kilos = 0.0, week = 0.0, weekRuns = 0, shoe = ""
    var shoes: [Shoe] = [], clubs: [Club] = [], events: [Event] = [], hidden: [String] = []
}

/// Everything the native screens show. Follows the documents by itself.
@MainActor
final class Log: ObservableObject {
    static let shared = Log()
    @Published private(set) var runs: [Run] = []
    @Published private(set) var health: [HealthDay] = []
    @Published private(set) var plan: [Planned] = []
    @Published private(set) var settings = Settings()
    @Published private(set) var posts: [Post] = []
    @Published private(set) var talk: [String: [Remark]] = [:]
    /// Saved routes: the line of each, by its id.
    @Published private(set) var routes: [String: String] = [:]
    /// The activity each saved route came from.
    private(set) var origins: [String: String] = [:]
    @Published private(set) var loaded = false
    /// Looks in a row that could not read the log.
    @Published private(set) var stuck = 0
    @Published private(set) var today = Day.text(.now)
    /// Changes when what is on a card reads differently although the activity is the same: a new day, other units.
    var stamp: String { today + (settings.metric ? " km" : " mi") }
    func newDay() {
        // after a flight the days follow the new time zone
        let here = TimeZone.current
        if here.identifier != zone { zone = here.identifier; Day.form.timeZone = here; streakKept = nil; changed() }
        let t = Day.text(.now); if t != today { today = t }
    }
    private var timer: Task<Void, Never>?
    private var lastLoad = Date.distantPast
    private var loads = 0
    private var speaking: Task<Bool, Never>?
    private var writing: Task<Bool, Never>?
    private var zone = TimeZone.current.identifier
    private var streakKept: (day: String, n: Int)?

    private init() {
        Task { await load() }
        Task { for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in true }) { newDay() } }
        Task { for await _ in NotificationCenter.default.notifications(named: .NSSystemTimeZoneDidChange).map({ _ in true }) { newDay() } }
    }

    func changed() {
        guard timer == nil else { return }
        // One change shows at once. While many workouts come in, the screens follow every three seconds instead of after each one.
        let wait = Date.now.timeIntervalSince(lastLoad) < 4 ? 3.0 : 0.3
        timer = Task { try? await Task.sleep(for: .seconds(wait)); guard !Task.isCancelled else { return }; timer = nil; await load(); lastLoad = .now }
    }

    private struct All: Sendable { var runs: [Run] = [], health: [HealthDay] = [], plan: [Planned] = [], settings = Settings(), posts: [Post] = [], talk: [String: [Remark]] = [:], routes: [String: String] = [:], origins: [String: String] = [:] }

    /// Shows the owner's own change without waiting for the next look at everything.
    private func now() async { timer?.cancel(); timer = nil; await load(); lastLoad = .now }

    private func load() async {
        loads += 1; let mine = loads
        guard let text = try? await DocStore.shared.all() else {
            // the files cannot be read right now, for example just after the iPhone was started: look again soon
            stuck += 1
            Task { try? await Task.sleep(for: .seconds(5)); changed() }
            return
        }
        if stuck > 0 { stuck = 0 }
        let a = await Task.detached(priority: .userInitiated) { Self.read(text) }.value
        newDay()
        // a newer look at everything has begun meanwhile
        guard mine == loads else { return }
        Units.metric = a.settings.metric
        // Tell the screens only about what really changed, so nothing on them is redrawn for no reason.
        if runs != a.runs { streakKept = nil; runs = a.runs }
        if health != a.health { health = a.health }; if plan != a.plan { plan = a.plan }; if settings != a.settings { settings = a.settings }
        if posts != a.posts { posts = a.posts }; if talk != a.talk { talk = a.talk }; origins = a.origins; if routes != a.routes { routes = a.routes }; if !loaded { loaded = true }
    }

    private nonisolated static func read(_ text: String) -> All {
        var a = All()
        for (path, t) in (try? JSONDecoder().decode([String: String].self, from: Data(text.utf8))) ?? [:] {
            guard let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] else { continue }
            let p = path.split(separator: "/").map(String.init), id = p[1]
            func n(_ d: [String: Any], _ k: String) -> Double? { (d[k] as? NSNumber)?.doubleValue }
            switch p[0] {
            case "runs": if let r = Run(id: id, o) { a.runs.append(r) }
            case "health": for (d, v) in o["days"] as? [String: [String: Any]] ?? [:] { a.health.append(HealthDay(id: d, sleep: n(v, "sleep"), rhr: n(v, "rhr"), hrv: n(v, "hrv"), vo2: n(v, "vo2"))) }
            case "plan": if let d = o["day"] as? String { a.plan.append(Planned(id: id, day: d, title: o["title"] as? String ?? "Workout", note: o["note"] as? String ?? "", dist: n(o, "dist") ?? 0, auto: (n(o, "auto") ?? 0) > 0 || o["auto"] as? Bool == true)) }
            case "config" where id == "main":
                a.settings.name = o["name"] as? String ?? ""; a.settings.metric = o["unit"] as? String == "km"
                a.settings.race = o["race"] as? String ?? ""; a.settings.goal = n(o, "goal") ?? 0
                if let z = (o["z"] as? [NSNumber])?.map(\.doubleValue), z.count == 4 { a.settings.zones = z }
                a.settings.max = n(o, "max") ?? 190; a.settings.rest = n(o, "rest") ?? 60; a.settings.kilos = n(o, "kg") ?? 0
                if let d = n(o, "rd"), d > 0 { a.settings.raceDist = d }
                a.settings.week = n(o, "week") ?? 0; a.settings.weekRuns = Int(n(o, "weekN") ?? 0); a.settings.shoe = o["shoe"] as? String ?? ""
                a.settings.hidden = o["hidden"] as? [String] ?? []
                func s(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
                a.settings.shoes = (o["shoes"] as? [[String: Any]] ?? []).map { Shoe(id: s($0, "id"), name: s($0, "name"), since: s($0, "since"), start: n($0, "start") ?? 0, gone: (n($0, "gone") ?? 0) != 0) }
                a.settings.clubs = (o["clubs"] as? [[String: Any]] ?? []).map { Club(id: s($0, "id"), name: s($0, "name"), place: s($0, "place"), link: s($0, "link")) }
                a.settings.events = (o["events"] as? [[String: Any]] ?? []).map { Event(id: s($0, "id"), type: s($0, "type"), name: s($0, "name"), day: s($0, "day"), time: s($0, "time"), place: s($0, "place"), by: s($0, "by"), link: s($0, "link"), dist: n($0, "rd") ?? 0, weekly: (n($0, "wk") ?? 0) != 0) }
            case "posts": if let d = o["day"] as? String { a.posts.append(Post(id: id, day: d, time: o["time"] as? String ?? "", text: o["text"] as? String ?? "", photos: o["ph"] as? [String] ?? [], talk: (o["talk"] as? NSNumber)?.boolValue ?? true)) }
            case "routes": if let l = o["line"] as? String { a.routes[id] = l; if let r = o["run"] as? String { a.origins[id] = r } }
            case "talk": a.talk[id] = (o["list"] as? [[String: Any]] ?? []).enumerated().map { i, x in Remark(id: "\(i)", text: x["text"] as? String ?? "", at: Date(timeIntervalSince1970: n(x, "at") ?? 0)) }
            default: break
            }
        }
        a.runs.sort { ($0.day + $0.time, $0.id) > ($1.day + $1.time, $1.id) }
        a.health.sort { $0.id < $1.id }; a.plan.sort { $0.day < $1.day }; a.posts.sort { $0.day + $0.time > $1.day + $1.time }
        return a
    }

    func track(_ id: String) async -> Track? {
        guard let t = try? await DocStore.shared.get("tracks/" + id), !t.isEmpty else { return nil }
        return await Task.detached { try? JSONDecoder().decode(Track.self, from: Data(t.utf8)) }.value
    }

    /// Changes some fields of an activity (NSNull removes one) and leaves the rest as it was.
    func edit(_ id: String, _ change: [String: Any]) async -> Bool { await inTurn { await self.editNow(id, change) } }
    /// A change reads what is stored and writes it back, so two at the same time would undo one another. They wait for each other.
    private func inTurn(_ f: @escaping @MainActor () async -> Bool) async -> Bool {
        let before = writing, mine = Task { @MainActor () -> Bool in _ = await before?.value; return await f() }
        writing = mine; return await mine.value
    }
    private func editNow(_ id: String, _ change: [String: Any]) async -> Bool {
        guard await WebHost.shared.edit("runs/" + id, change) else { return false }
        guard let t = try? await DocStore.shared.get("runs/" + id), let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] else { return false }
        // Shown at once. A look at everything that began before this is out of date; the next one is on its way.
        loads += 1
        if let r = Run(id: id, o), let i = runs.firstIndex(where: { $0.id == id }) { runs[i] = r }
        changed(); return true
    }

    /// Changes some of the settings (NSNull removes one) and leaves the rest as it was.
    func configure(_ change: [String: Any]) async -> Bool { await inTurn { await self.configureNow(change) } }
    /// Changes one of the lists in the settings, read at its turn, so two quick changes never undo one another.
    func rewrite(_ key: String, _ more: [String: Any] = [:], _ f: @escaping ([[String: Any]]) -> [[String: Any]]) async -> Bool {
        await inTurn {
            guard let o = await self.main() else { return false }
            return await self.configureNow(more.merging([key: f(o[key] as? [[String: Any]] ?? [])]) { $1 })
        }
    }
    /// The settings as they are stored. Nothing when they cannot be read: taken for empty, the next change would wipe them.
    private func main() async -> [String: Any]? {
        guard let t = try? await DocStore.shared.get("config/main") else { return nil }
        return t.isEmpty ? [:] : (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any]
    }
    private func configureNow(_ change: [String: Any]) async -> Bool {
        guard var o = await main() else { return false }
        for (k, v) in change { if v is NSNull { o[k] = nil } else { o[k] = v } }
        return await save("config/main", o)
    }

    func save(_ path: String, _ o: [String: Any]) async -> Bool {
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return false }
        guard await WebHost.shared.save(path, String(decoding: d, as: UTF8.self)) else { return false }
        if !path.hasPrefix("photos/") { await now() }
        return true
    }

    /// Stores pictures small enough to keep, and answers their names.
    func keep(_ pictures: [UIImage]) async -> [String] {
        var out: [String] = []
        for (i, p) in pictures.prefix(6).enumerated() {
            let id = "p\(Int(Date.now.timeIntervalSince1970 * 1000))\(i)"
            // they were made small when they were chosen
            guard let t = await Task.detached(priority: .userInitiated, operation: { p.jpegData(compressionQuality: 0.8).map { "data:image/jpeg;base64," + $0.base64EncodedString() } }).value else { continue }
            if await save("photos/" + id, ["d": t]) { out.append(id) }
        }
        return out
    }

    func remark(_ id: String, _ text: String) async -> Bool {
        // Added to what is stored, not to what is shown, and one after the other, so no remark can push out another.
        let before = speaking
        let mine = Task { () -> Bool in
            _ = await before?.value
            guard let t = try? await DocStore.shared.get("talk/" + id) else { return false }
            let old = ((try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any])?["list"] as? [[String: Any]] ?? []
            return await save("talk/" + id, ["list": old + [["text": text, "at": Date.now.timeIntervalSince1970]]])
        }
        speaking = mine
        return await mine.value
    }

    func unremark(_ id: String, _ r: Remark) async -> Bool {
        let before = speaking
        let mine = Task { () -> Bool in
            _ = await before?.value
            guard let t = try? await DocStore.shared.get("talk/" + id), var list = ((try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any])?["list"] as? [[String: Any]] else { return false }
            guard let i = list.firstIndex(where: { $0["text"] as? String == r.text && abs((($0["at"] as? NSNumber)?.doubleValue ?? 0) - r.at.timeIntervalSince1970) < 0.01 }) else { return true }
            list.remove(at: i); return await save("talk/" + id, ["list": list])
        }
        speaking = mine
        return await mine.value
    }

    func drop(_ id: String) async -> Bool {
        guard await WebHost.shared.drop(id) else { return false }
        if talk[id] != nil { _ = await WebHost.shared.remove("talk/" + id) }
        await now(); return true
    }

    /// Calories worked out from the weight, for an activity that came without them. The same sum as calEst in web/core.js.
    func calories(_ r: Run) -> Double? {
        guard settings.kilos > 0, r.cal == nil, r.sec > 0 else { return nil }
        let h = r.sec / 3600, km = r.dist / 1000, up = (r.elev ?? 0) * 0.0094, v = km / h
        var c = 0.0
        switch r.kind {
        case "swim": c = 5 * h
        case "soccer": c = 6 * h
        case "strength": c = 2.5 * h
        case "run": c = km > 0 ? km + up : 0
        case "walk", "hike": c = km > 0 ? km * 0.55 + up : 0
        case "ride": c = km > 0 ? (v < 16 ? 3 : v < 19 ? 5.8 : v < 22.5 ? 7 : v < 26 ? 9 : 11) * h : 0
        default: break
        }
        let n = (c * settings.kilos / 10).rounded() * 10
        return n > 0 ? n : nil
    }

    func saved(_ r: Run) -> Bool { r.line.isEmpty ? r.keep : !marks(r).isEmpty }
    /// Its saved routes. One whose line changed, because the activity was cut, is still its own.
    private func marks(_ r: Run) -> [String] { routes.filter { $0.value == r.line || origins[$0.key] == r.id }.map(\.key) }
    /// Saves the route of an activity under Maps, or takes it out again. One without a route only gets a mark.
    func bookmark(_ r: Run, _ track: Track?) async -> Bool {
        if r.line.isEmpty { return await edit(r.id, ["keep": r.keep ? NSNull() as Any : 1 as Any]) }
        let old = marks(r)
        if !old.isEmpty { for k in old { if !(await WebHost.shared.remove("routes/" + k)) { return false } }; await now(); return true }
        return await save("routes/rt\(Int(Date.now.timeIntervalSince1970 * 1000))", route(r, track))
    }
    /// After an activity was cut its saved route follows, under the name it had.
    func renew(_ id: String) async {
        // what the editor wrote may not have reached the screens yet
        await now(); guard let r = runs.first(where: { $0.id == id }) else { return }
        for k in marks(r) where routes[k] != r.line && !r.line.isEmpty {
            guard let t = try? await DocStore.shared.get("routes/" + k), var o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] else { continue }
            for (n, v) in route(r, await track(r.id)) where n != "name" { o[n] = v }
            _ = await save("routes/" + k, o)
        }
    }
    /// A route saved by an older version learns which activity it came from, before the activity can be cut.
    func claim(_ r: Run) async {
        for k in marks(r) where origins[k] == nil && !r.line.isEmpty {
            guard let t = try? await DocStore.shared.get("routes/" + k), var o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] else { continue }
            o["run"] = r.id; _ = await save("routes/" + k, o)
        }
    }
    private func route(_ r: Run, _ track: Track?) -> [String: Any] {
        var path = r.line
        if let a = track?.la, let b = track?.lo, a.count == b.count, a.count > 1 {
            let step = Swift.max(1, a.count / 600), e = track?.e
            var points: [String] = []
            for i in stride(from: 0, to: a.count, by: step) {
                guard let x = a[i], let y = b[i] else { continue }
                var p = String(format: "%.5f,%.5f", x, y)
                if let e, e.count == a.count, let h = e[i] { p += ",\(Int(h.rounded()))" }
                points.append(p)
            }
            path = points.joined(separator: " ")
        }
        return ["run": r.id, "name": String(r.name.prefix(60)), "kind": r.kind, "day": r.day, "dist": Int(r.dist.rounded()), "elev": Int((r.elev ?? 0).rounded()), "line": r.line, "path": path]
    }

    // MARK: Totals

    struct Sum { var n = 0, dist = 0.0, sec = 0.0, climb = 0.0 }
    func sum(_ from: Date, _ to: Date = .distantFuture, _ kind: String = "run") -> Sum {
        let a = Day.text(from), b = to == .distantFuture ? "9999" : Day.text(to)
        return runs.reduce(into: Sum()) { s, r in if r.kind == kind, r.day >= a, r.day < b { s.n += 1; s.dist += r.dist; s.sec += r.sec; s.climb += r.elev ?? 0 } }
    }
    struct Week: Identifiable { let id: Date; let sum: Sum }
    func weeks(_ n: Int, _ kind: String) -> [Week] {
        let now = Day.monday(.now)
        return (0..<n).reversed().map { i in let a = Day.add(now, -7 * i); return Week(id: a, sum: sum(a, Day.add(a, 7), kind)) }
    }
    /// Weeks in a row with any activity.
    var streak: Int {
        let today = Day.text(.now)
        if let k = streakKept, k.day == today { return k.n }
        let n = countStreak(); streakKept = (today, n); return n
    }
    private func countStreak() -> Int {
        let have = Set(runs.map { Day.text(Day.monday($0.date)) })
        var a = Day.monday(.now), n = 0
        if !have.contains(Day.text(a)) { a = Day.add(a, -7) }
        while have.contains(Day.text(a)) { n += 1; a = Day.add(a, -7) }
        return n
    }
}

enum Day {
    fileprivate static let form: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f }()
    static func date(_ s: String) -> Date { form.date(from: s) ?? .distantPast }
    static func text(_ d: Date) -> String { form.string(from: d) }
    static func add(_ d: Date, _ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: d) ?? d }
    static func monday(_ d: Date) -> Date { let s = Calendar.current.startOfDay(for: d); return add(s, -((Calendar.current.component(.weekday, from: s) + 5) % 7)) }
}

@MainActor
enum Units {
    static var metric = false
    static var length: Double { metric ? 1000 : 1609.344 }
    static var short: String { metric ? "km" : "mi" }
    static func distance(_ m: Double, _ digits: Int = 2) -> String { (m / length).formatted(.number.precision(.fractionLength(digits))) + " " + short }
    /// A plan keeps the words it was made with, so its distances and paces are turned into the unit in use now. The same as inU in web/index.html.
    static func words(_ text: String) -> String {
        let f = 1.609344, km = metric
        func pace(_ t: Substring) -> String {
            let q = t.split(separator: ":").compactMap { Double($0) }; guard q.count == 2 else { return String(t) }
            let s: Double = (q[0] * 60 + q[1]) * (km ? 1 / f : f); return clock((s / 5).rounded() * 5)
        }
        func far(_ t: Substring) -> Double { max(0.5, ((Double(t) ?? 0) * (km ? f : 1 / f) * 2).rounded() / 2) }
        func said(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
        let paces = try? Regex(#"(\d+:\d\d)(?: to (\d+:\d\d))? a "# + (km ? "mile" : "km"), as: (Substring, Substring, Substring?).self)
        let lengths = try? Regex(km ? #"(\d+(?:\.\d+)?) miles?\b"# : #"(\d+(?:\.\d+)?) km\b"#, as: (Substring, Substring).self)
        guard let paces, let lengths else { return text }
        var t = text.replacing(paces) { m in pace(m.output.1) + (m.output.2.map { " to " + pace($0) } ?? "") + (km ? " a km" : " a mile") }
        for (mile, metre) in [("x half mile", "x 800 m"), ("x quarter mile", "x 400 m")] { t = km ? t.replacingOccurrences(of: mile, with: metre) : t.replacingOccurrences(of: metre + "\\b", with: mile, options: .regularExpression) }
        return t.replacing(lengths) { m in let v = far(m.output.1); return said(v) + (km ? " km" : v == 1 ? " mile" : " miles") }
    }
    static func climb(_ m: Double) -> String { Int((metric ? m : m / 0.3048).rounded()).formatted() + (metric ? " m" : " ft") }
    static func clock(_ s: Double) -> String { let n = Int(s.rounded()), h = n / 3600, m = n % 3600 / 60; return h > 0 ? String(format: "%d:%02d:%02d", h, m, n % 60) : String(format: "%d:%02d", m, n % 60) }
    static func hours(_ s: Double) -> String { let m = Int((s / 60).rounded()); return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m" }
    static func pace(_ sec: Double, _ m: Double) -> String { m > 0 ? clock(sec / (m / length)) + " /" + short : "" }
    static func speed(_ sec: Double, _ m: Double) -> String { sec > 0 ? (m / length / sec * 3600).formatted(.number.precision(.fractionLength(1))) + (metric ? " km/h" : " mph") : "" }
}
