import Foundation

/// Challenges, trophies, likely race times and effort. The same rules as web/core.js.
struct Challenge: Identifiable { let id, title, unit, art: String; let have, want: Double, left: Int; var done: Bool { have >= want } }
struct Trophy: Identifiable { let id, title, day, label, art: String }
struct Effort: Identifiable { let run: Run, sec: Double, exact: Bool; var id: String { run.id } }

@MainActor
extension Log {
    private struct Goal { let id: String, want: Double, unit, art, name: String; let get: ((Run) -> Double)? }
    private var goals: [Goal] {
        let mi = 1609.344
        return [
            Goal(id: "min", want: 400, unit: "min", art: "e-c400", name: "400 minutes") { $0.sec / 60 },
            Units.metric ? Goal(id: "dist", want: 80, unit: "km", art: "e-c80", name: "80 km run") { $0.kind == "run" ? $0.dist / 1000 : 0 }
                : Goal(id: "dist", want: 50, unit: "mi", art: "e-c50", name: "50-mile run") { $0.kind == "run" ? $0.dist / mi : 0 },
            Units.metric ? Goal(id: "climb", want: 3000, unit: "m", art: "e-c3k", name: "3,000 m climb") { $0.elev ?? 0 }
                : Goal(id: "climb", want: 10000, unit: "ft", art: "e-c10k", name: "10,000 ft climb") { ($0.elev ?? 0) * 3.28084 },
            Goal(id: "days", want: 12, unit: "days", art: "e-c12", name: "12 active days", get: nil)
        ]
    }

    var challenges: [Challenge] {
        let now = Day.text(.now), m = String(now.prefix(7)), list = runs.filter { $0.day.hasPrefix(m) && $0.day <= now }
        guard !list.isEmpty else { return [] }
        let last = Calendar.current.range(of: .day, in: .month, for: .now)?.count ?? 30, left = last - (Int(now.suffix(2)) ?? 0), month = Date.now.formatted(.dateTime.month(.wide))
        return goals.map { g in
            let have = g.get.map { f in list.reduce(0) { $0 + f($1) } } ?? Double(Set(list.map(\.day)).count)
            return Challenge(id: m + "-" + g.id, title: month + " " + g.name, unit: g.unit, art: g.art, have: have, want: g.want, left: left)
        }
    }

    var trophies: [Trophy] {
        let list = runs.filter { !$0.day.isEmpty }.sorted { $0.day + $0.time < $1.day + $1.time }
        var out: [Trophy] = []
        func ord(_ n: Int) -> String { String(n) + (11...13 ~= n % 100 ? "th" : ["st", "nd", "rd"][safe: n % 10 - 1] ?? "th") }
        for n in [1, 10, 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000] where list.count >= n {
            out.append(Trophy(id: "n\(n)", title: n == 1 ? "First activity" : ord(n) + " activity", day: list[n - 1].day, label: n == 1 ? "First Activity" : ord(n) + " Activity", art: "e-t\(n)"))
        }
        let on = list.filter { $0.kind == "run" && $0.dist > 0 }
        for (t, d, a) in [("5K", 5000.0, "e-t5k"), ("10K", 10000, "e-t10k"), ("15K", 15000, "e-t15k"), ("Half marathon", 21097.5, "e-thalf"), ("Marathon", 42195, "e-tfull")] {
            if let r = on.first(where: { $0.dist >= d }) { out.append(Trophy(id: "d\(Int(d))", title: "First \(t) run", day: r.day, label: "First " + t, art: a)) }
        }
        var sum = 0.0, marks = [100, 250, 500, 1000][...]
        for r in on { sum += r.dist / Units.length; while let n = marks.first, sum >= Double(n) { let w = "\(n.formatted()) \(Units.metric ? "km" : "miles")"; out.append(Trophy(id: "s\(n)", title: w + " of running in all", day: r.day, label: w, art: "e-s\(n)")); marks.removeFirst() } }
        for (m, all) in Dictionary(grouping: list, by: { String($0.day.prefix(7)) }) {
            let d = Day.date(m + "-01")
            for g in goals {
                var t = 0.0, seen = Set<String>()
                let hit = all.first { r in if let f = g.get { t += f(r); return t >= g.want }; seen.insert(r.day); return Double(seen.count) >= g.want }
                if let hit { out.append(Trophy(id: m + "-" + g.id, title: "\(d.formatted(.dateTime.month(.wide))) \(g.name)", day: hit.day, label: "\(d.formatted(.dateTime.month(.abbreviated))) \(m.prefix(4))", art: g.art)) }
            }
        }
        return out.enumerated().sorted { ($0.element.day, $0.offset) > ($1.element.day, $1.offset) }.map(\.element)
    }

    static let lengths: [(name: String, m: Double)] = [("400 m", 400), ("Half mile", 804.672), ("1 km", 1000), ("1 mile", 1609.344), ("2 mile", 3218.688), ("5K", 5000), ("10K", 10000), ("15K", 15000), ("10 mile", 16093.44), ("20K", 20000), ("Half marathon", 21097.5), ("Marathon", 42195)]

    /// The fastest runs over one distance. Without a track the time comes from the run's average pace.
    func efforts(_ name: String) -> [Effort] {
        guard let m = Self.lengths.first(where: { $0.name == name })?.m else { return [] }
        return runs.filter { $0.kind == "run" && $0.dist > 0 && $0.sec > 0 }.compactMap { r in
            if let s = r.best[name] { return Effort(run: r, sec: s, exact: true) }
            return r.best.isEmpty && r.dist >= m ? Effort(run: r, sec: r.sec * m / r.dist, exact: false) : nil
        }
        .sorted { $0.sec < $1.sec }
    }

    /// The likely time over `m` metres, from the best effort of at least 3 km in the 120 days before `day`.
    func predict(_ m: Double, before day: Date = .now) -> Double? {
        let to = Day.text(day), from = Day.text(Day.add(day, -120))
        return runs.filter { $0.kind == "run" && $0.day > from && $0.day <= to }.flatMap { r -> [(Double, Double)] in
            var a = Self.lengths.compactMap { l in r.best[l.name].map { (l.m, $0) } }.filter { $0.0 >= 3000 }
            if r.dist >= 4000, r.sec > 0 { a.append((r.dist, r.sec)) }
            return a
        }
        .map { $0.1 * pow(m / $0.0, 1.06) }.min()
    }

    func load(_ r: Run) -> Double {
        guard r.sec > 0, let h = r.hr else { return 0 }
        let x = min(1, max(0, (h - settings.rest) / max(1, settings.max - settings.rest)))
        return r.sec / 60 * x * 0.64 * exp(1.92 * x)
    }
    func week(_ monday: Date) -> [Run] { let a = Day.text(monday), b = Day.text(Day.add(monday, 7)); return runs.filter { $0.day >= a && $0.day < b } }

    /// Days until the race. Nil without one, or after it.
    var raceDays: Int? {
        guard !settings.race.isEmpty else { return nil }
        let n = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Day.date(settings.race)).day ?? -1
        return n >= 0 ? n : nil
    }
    var raceName: String { ["5000": "5K", "10000": "10K", "21097": "Half Marathon"][String(Int(settings.raceDist))] ?? "Marathon" }
    var letter: String { settings.name.isEmpty ? "c" : settings.name.prefix(1).lowercased() }
    var shownName: String { settings.name.isEmpty ? "Your Log" : settings.name }
}

extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

@MainActor
extension Units {
    /// Time the way the feed shows it: 55m 42s, or 1h 4m.
    static func feed(_ s: Double) -> String { let n = Int(s.rounded()), h = n / 3600, m = n % 3600 / 60; return h > 0 ? "\(h)h \(m)m" : m > 0 ? "\(m)m \(n % 60)s" : "\(n)s" }
    static func far(_ m: Double) -> String { let v = m / length; return (v >= 100 ? Int(v.rounded()).formatted() : v.formatted(.number.precision(.fractionLength(0...1)))) + " " + short }
    static func count(_ v: Double, _ unit: String) -> String {
        switch unit {
        case "min": hours(v * 60)
        case "mi", "km": v.formatted(.number.precision(.fractionLength(0...1))) + " " + unit
        case "days" where Int(v) == 1: "1 day"
        default: Int(v).formatted() + " " + unit
        }
    }
    static var fahrenheit: Bool { let t = UserDefaults.standard.string(forKey: "temp") ?? ""; return t.isEmpty ? !metric : t == "f" }
    static func temp(_ c: Double) -> String { fahrenheit ? "\(Int((c * 9 / 5 + 32).rounded())) °F" : "\(Int(c.rounded())) °C" }
}

extension Day {
    static func span(_ a: Date) -> String {
        let b = add(a, 6), f = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return a.formatted(f) + " – " + b.formatted(f.year())
    }
    static func nice(_ s: String) -> String { date(s).formatted(.dateTime.month(.abbreviated).day().year()) }
    /// Today at 1:38 PM, Yesterday at 8:20 AM, December 28, 2026 at 1:56 PM
    static func when(_ day: String, _ time: String, short: Bool = false) -> String {
        let d = date(day), c = Calendar.current, word = c.isDateInToday(d) ? "Today" : c.isDateInYesterday(d) ? "Yesterday" : d.formatted(.dateTime.month(short ? .abbreviated : .wide).day().year())
        let p = time.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2, let t = c.date(bySettingHour: p[0], minute: p[1], second: 0, of: d) else { return word }
        return word + " at " + t.formatted(date: .omitted, time: .shortened).replacingOccurrences(of: "\u{202F}", with: "\u{00A0}")
    }
}
