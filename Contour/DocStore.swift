import Foundation

/// Contour's documents, one JSON file each: Application Support/log/<collection>/<id>.json.
/// Included in the iPhone's own backup. They leave the phone only through LiveLink, when the owner connects it.
actor DocStore {
    enum Failure: LocalizedError {
        case path
        var errorDescription: String? { "That document name is not allowed." }
    }

    /// Big documents, read one at a time instead of at launch.
    private static let heavy: Set<String> = ["tracks", "photos"]
    private let root: URL
    #if DEBUG
    static let shared = Demo.on ? DocStore(root: Demo.fill()) : DocStore()
    #else
    static let shared = DocStore()
    #endif
    /// Told about every change, with the document's name.
    private var watch: (@Sendable (String) -> Void)?
    func onChange(_ f: @escaping @Sendable (String) -> Void) { watch = f }

    init(root: URL? = nil) {
        self.root = root ?? URL.applicationSupportDirectory.appending(path: "log", directoryHint: .isDirectory)
    }

    private func file(_ path: String) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9_-]{1,120}/) != nil }) else { throw Failure.path }
        return root.appending(path: String(parts[0])).appending(path: parts[1] + ".json")
    }

    /// Every small document, as { "runs/a1": "<json text>" }.
    func all() throws -> String {
        let fm = FileManager.default
        var out: [String: String] = [:]
        let folders = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for folder in folders where !Self.heavy.contains(folder.lastPathComponent) {
            for f in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
                // A file that is there but cannot be read must stop the start, or it would look deleted.
                out[folder.lastPathComponent + "/" + f.deletingPathExtension().lastPathComponent] = try String(contentsOf: f, encoding: .utf8)
            }
        }
        return String(decoding: try JSONEncoder().encode(out), as: UTF8.self)
    }

    func get(_ path: String) throws -> String {
        let f = try file(path)
        guard FileManager.default.fileExists(atPath: f.path) else { return "" }
        return try String(contentsOf: f, encoding: .utf8)
    }

    func set(_ path: String, _ text: String) throws {
        let f = try file(path)
        try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: f, options: .atomic)
        watch?(path)
    }

    func delete(_ path: String) throws {
        let f = try file(path)
        if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) }
        watch?(path)
    }

    /// A name for this installation, so a backup knows where it was made.
    static var phone: String {
        if let p = UserDefaults.standard.string(forKey: "phone.name") { return p }
        let p = UUID().uuidString; UserDefaults.standard.set(p, forKey: "phone.name"); return p
    }
    static let extra = "config/phone", choices = ["temp", "feedOrder", "highlight", "picture", "showBody"]
    /// Puts back the choices that were not made on this iPhone yet.
    static func choose(_ text: String) -> Int {
        let was = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
        let new = choices.filter { was[$0] is NSNumber || was[$0] is String }.filter { UserDefaults.standard.object(forKey: $0) == nil }
        for k in new { UserDefaults.standard.set(was[k], forKey: k) }
        return new.count
    }
    /// Writes every document into one file.
    func backup() throws -> URL {
        // Written piece by piece: with many photos the whole log would not fit in memory.
        let fm = FileManager.default, day = Date.now.formatted(.iso8601.year().month().day()), out = fm.temporaryDirectory.appending(path: "Contour backup \(day).json")
        try Data().write(to: out); let h = try FileHandle(forWritingTo: out); defer { try? h.close() }
        func line(_ t: String) throws -> Data { try JSONEncoder().encode(t) }
        try h.write(contentsOf: Data(#"{"contour":2,"phone":"#.utf8) + line(Self.phone) + Data(#","docs":{"#.utf8))
        var first = true
        for folder in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            for f in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
                try autoreleasepool {
                    let name = folder.lastPathComponent + "/" + f.deletingPathExtension().lastPathComponent, text = try String(contentsOf: f, encoding: .utf8)
                    try h.write(contentsOf: Data((first ? "" : ",").utf8) + line(name) + Data(":".utf8) + line(text)); first = false
                }
            }
        }
        // choices that live outside the documents
        let mine = Self.choices.reduce(into: [String: Any]()) { o, k in if let v = UserDefaults.standard.object(forKey: k) { o[k] = v } }
        if let d = try? JSONSerialization.data(withJSONObject: mine) { try h.write(contentsOf: Data((first ? "" : ",").utf8) + line(Self.extra) + Data(":".utf8) + line(String(decoding: d, as: UTF8.self))) }
        try h.write(contentsOf: Data("}}".utf8)); return out
    }

    /// The names of all documents except photos, which never go to the live link.
    func names() -> [String] {
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent != "photos" }.flatMap { folder in
            ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }.map { folder.lastPathComponent + "/" + $0.deletingPathExtension().lastPathComponent }
        }
    }
}
