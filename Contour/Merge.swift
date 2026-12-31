import Foundation

/// Putting a backup back onto what is already there. Also built into the tests.
enum Merge {
    private static let cutKeys = ["sec", "dist", "hr", "max", "elev", "best", "line", "laps", "cad", "pow", "powm", "hz", "pp", "cal"]
    private static func trimmed(_ have: [String: Any], _ old: [String: Any]) -> Bool { have["cut"] == nil && old["cut"] is [String: Any] }
    static func trimmed(_ have: String, _ old: String) -> Bool {
        func read(_ t: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any] ?? [:] }
        return !have.isEmpty && trimmed(read(have), read(old))
    }
    /// Apple Health may have brought the workouts back before the backup does. This puts what the owner had added
    /// to them back, without changing anything written since. Nil when nothing is missing.
    static func fill(_ path: String, _ have: String, _ old: String) -> String? {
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
        if path.hasPrefix("runs/") {
            // a corrected date, time or kind
            if empty(o["mv"]), !empty(b["mv"]) { for k in ["mv", "day", "time"] where !empty(b[k]) { o[k] = b[k] }; new = true }
            if let was = b["kind"] as? String, was != o["kind"] as? String { o["kind"] = was; new = true }
            // a trimmed activity: its numbers and its short line belong to the trimmed track
            if trimmed(o, b) { for k in ["cut", "beats"] + cutKeys { o[k] = empty(b[k]) ? nil : b[k] }; new = true }
        }
        guard new, let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
}
