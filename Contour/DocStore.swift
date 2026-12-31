import Foundation

/// Contour's documents, one JSON file each: Application Support/log/<collection>/<id>.json.
/// Included in the iPhone's own backup. Nothing leaves the phone.
actor DocStore {
    enum Failure: LocalizedError {
        case path
        var errorDescription: String? { "That document name is not allowed." }
    }

    /// Big documents, read one at a time instead of at launch.
    private static let heavy: Set<String> = ["tracks", "photos"]
    private let root: URL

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
    }

    func delete(_ path: String) throws {
        let f = try file(path)
        if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) }
    }
}
