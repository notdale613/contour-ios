import Foundation

/// A backup file, read one document at a time: with many photos the whole log would not fit in memory.
struct BackupFile: @unchecked Sendable {
    let phone: String?
    let names: [String]
    private let data: Data, places: [String: Range<Int>]

    init?(_ d: Data) {
        var phone: String?, places: [String: Range<Int>] = [:], good = false
        d.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            var i = 0; let n = b.count
            func space() { while i < n, b[i] == 32 || b[i] == 10 || b[i] == 13 || b[i] == 9 { i += 1 } }
            func eat(_ c: UInt8) -> Bool { space(); guard i < n, b[i] == c else { return false }; i += 1; return true }
            func word() -> Range<Int>? {
                space(); let a = i; guard i < n, b[i] == 34 else { return nil }; i += 1
                while i < n, b[i] != 34 { i += b[i] == 92 ? 2 : 1 }
                guard i < n else { return nil }; i += 1; return a..<i
            }
            func text(_ r: Range<Int>) -> String? { try? JSONDecoder().decode(String.self, from: Data(b[r])) }
            guard eat(123) else { return }
            repeat {
                guard let k = word(), let key = text(k), eat(58) else { return }
                space()
                if key == "docs" {
                    guard eat(123) else { return }
                    if !eat(125) {
                        repeat { guard let k = word(), let name = text(k), eat(58), let v = word() else { return }; places[name] = v } while eat(44)
                        guard eat(125) else { return }
                    }
                    good = true
                } else if i < n, b[i] == 34 { guard let v = word() else { return }; if key == "phone" { phone = text(v) } }
                else { while i < n, b[i] != 44, b[i] != 125 { i += 1 } }
            } while eat(44)
            if !eat(125) { good = false }
        }
        guard good else { return nil }
        self.phone = phone; self.places = places; data = d; names = places.keys.sorted()
    }
    subscript(_ name: String) -> String? {
        guard let r = places[name] else { return nil }
        return try? JSONDecoder().decode(String.self, from: data.subdata(in: data.startIndex + r.lowerBound..<data.startIndex + r.upperBound))
    }
}

/// Putting a backup back onto what is already there. Also built into the tests.
enum Merge {
    private static let cutKeys = ["sec", "dist", "hr", "max", "elev", "best", "line", "laps", "cad", "pow", "powm", "hz", "pp", "cal"]
    private static func trimmed(_ have: [String: Any], _ old: [String: Any]) -> Bool { have["cut"] == nil && old["cut"] is [String: Any] }
    static func trimmed(_ have: String, _ old: String) -> Bool {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        return !have.isEmpty && trimmed(read(have), read(old))
    }
    /// The owner had corrected the distance or the time, and here it is not.
    private static func corrected(_ have: [String: Any], _ old: [String: Any]) -> Bool { ["dk", "sk"].contains { have[$0] == nil && old[$0] != nil } && have["cut"] == nil && old["cut"] == nil }
    static func corrected(_ have: String, _ old: String) -> Bool {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        return !have.isEmpty && corrected(read(have), read(old))
    }
    /// Apple Health may have brought the workouts back before the backup does. This puts what the owner had added
    /// to them back, without changing anything written since. Nil when nothing is missing.
    /// A backup made by this same installation is older than what is here, so it corrects nothing.
    static func fill(_ path: String, _ have: String, _ old: String, same: Bool = false) -> String? {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        func empty(_ v: Any?) -> Bool { v == nil || v is NSNull || (v as? String)?.isEmpty == true || (v as? [Any])?.isEmpty == true }
        var o = read(have); let b = read(old); var new = false
        let keys = path.hasPrefix("runs/") ? ["title", "notes", "fav", "keep", "mus", "shoe", "rpe", "tag", "ph"] : path == "config/main" ? Array(b.keys) : []
        for k in keys {
            if empty(o[k]), !empty(b[k]) { o[k] = b[k]; new = true } else if ["shoes", "clubs", "events"].contains(k), let mine = o[k] as? [[String: Any]], let was = b[k] as? [[String: Any]] {
                let ids = Set(mine.compactMap { $0["id"] as? String }), more = was.filter { !ids.contains($0["id"] as? String ?? "") }
                if !more.isEmpty { o[k] = mine + more; new = true }
            }
        }
        if path.hasPrefix("health/") || path == "config/gone" {
            // one document for a whole year of days, or for everything that was deleted: joined piece by piece
            let k = path == "config/gone" ? "ids" : "days"
            var mine = o[k] as? [String: Any] ?? [:]
            for (day, was) in b[k] as? [String: Any] ?? [:] {
                if var now = mine[day] as? [String: Any], let was = was as? [String: Any] {
                    for (n, v) in was where empty(now[n]) && !empty(v) { now[n] = v; new = true }
                    mine[day] = now
                } else if mine[day] == nil { mine[day] = was; new = true }
            }
            o[k] = mine
        }
        if path.hasPrefix("talk/"), let was = b["list"] as? [[String: Any]] {
            func at(_ x: [String: Any]) -> Double { (x["at"] as? NSNumber)?.doubleValue ?? 0 }
            let mine = o["list"] as? [[String: Any]] ?? [], more = was.filter { w in !mine.contains { abs(at($0) - at(w)) < 0.01 && $0["text"] as? String == w["text"] as? String } }
            if !more.isEmpty { o["list"] = (mine + more).sorted { at($0) < at($1) }; new = true }
        }
        if path.hasPrefix("runs/"), !same {
            // a corrected date, time or kind
            if empty(o["mv"]), !empty(b["mv"]) { for k in ["mv", "day", "time", "kk"] where !empty(b[k]) { o[k] = b[k] }; new = true }
            // a distance or time the owner corrected
            if corrected(o, b) { for k in ["dist", "sec", "best", "hz", "pp", "dk", "sk"] { o[k] = empty(b[k]) ? nil : b[k] }; new = true }
            if let was = b["kind"] as? String, was != o["kind"] as? String, empty(o["kk"]) { o["kind"] = was; o["kk"] = 1; new = true }
            // a trimmed activity: its numbers and its short line belong to the trimmed track
            if trimmed(o, b) { for k in ["cut", "beats"] + cutKeys { o[k] = empty(b[k]) ? nil : b[k] }; new = true }
        }
        guard new, let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    /// Activities that had been deleted before the backup was made and that Apple Health brought back since.
    static func unwanted(gone: String, runs: [String: String], keep: Set<String>) -> [String] {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        let ids = read(gone)["ids"] as? [String: Any] ?? [:]
        let times = ids.values.compactMap { (($0 as? [String: Any])?["ts"] as? NSNumber)?.doubleValue }
        return runs.filter { id, text in
            if keep.contains(id) { return false }
            if ids[id] != nil { return true }
            guard let t = (read(text)["ts"] as? NSNumber)?.doubleValue else { return false }
            return times.contains { abs($0 - t) < 60 }
        }.keys.sorted()
    }
}

enum PlanWords {
    /// A plan keeps the words it was made with, so its distances and paces are turned into the unit in use now. The same as inU in web/index.html.
    static func turned(_ text: String, metric km: Bool) -> String {
        let f = 1.609344
        func pace(_ t: Substring) -> String {
            let q = t.split(separator: ":").compactMap { Double($0) }; guard q.count == 2 else { return String(t) }
            let s: Double = (q[0] * 60 + q[1]) * (km ? 1 / f : f); let n = Int((s / 5).rounded() * 5); return String(format: "%d:%02d", n / 60, n % 60)
        }
        func far(_ t: Substring) -> Double { ((Double(t) ?? 0) * (km ? f : 1 / f) * 10).rounded() / 10 }
        func said(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
        let paces = try? Regex(#"(\d+:\d\d)(?: to (\d+:\d\d))? a "# + (km ? "mile" : "km"), as: (Substring, Substring, Substring?).self)
        let lengths = try? Regex(km ? #"(\d+(?:\.\d+)?) miles?\b"# : #"(\d+(?:\.\d+)?) km\b"#, as: (Substring, Substring).self)
        guard let paces, let lengths else { return text }
        var t = text.replacing(paces) { m in pace(m.output.1) + (m.output.2.map { " to " + pace($0) } ?? "") + (km ? " a km" : " a mile") }
        for (mile, metre) in [("x half mile", "x 800 m"), ("x quarter mile", "x 400 m")] { t = km ? t.replacingOccurrences(of: mile, with: metre) : t.replacingOccurrences(of: metre + "\\b", with: mile, options: .regularExpression) }
        return t.replacing(lengths) { m in let v = far(m.output.1); return said(v) + (km ? " km" : v == 1 ? " mile" : " miles") }
    }
}
