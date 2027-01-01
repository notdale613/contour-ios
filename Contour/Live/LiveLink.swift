import BackgroundTasks
import Foundation
import JavaScriptCore
import Security
import UIKit

/// Sends every change to the owner's own mailbox (see server/), where Claude can read it. Does nothing until it is connected.
@MainActor
final class LiveLink: ObservableObject {
    static let shared = LiveLink()

    @Published private(set) var address: URL?
    @Published private(set) var lastSent: Date?
    @Published private(set) var waiting = 0
    /// Why the link went off by itself is kept until it is connected again.
    @Published private(set) var problem: String? = UserDefaults.standard.string(forKey: "live.why")
    @Published private(set) var busy = false
    var connected: Bool { address != nil }
    /// What the owner gives to Claude. Anyone who has it can read the log.
    var claudeLink: String? { address.flatMap { a in Vault.get("read").map { a.absoluteString + "/mcp/" + $0 } } }

    private let keep = UserDefaults.standard
    /// Changed documents, with a number that goes up when one changes again while it is being sent.
    private var pending: [String: Int] = [:] { didSet { waiting = pending.count } }
    private var count = 0
    private var sending = false
    private var timer: Task<Void, Never>?
    private var tries = 0

    private init() {
        address = keep.string(forKey: "live.address").flatMap(URL.init(string:))
        lastSent = keep.object(forKey: "live.sent") as? Date
        for p in keep.stringArray(forKey: "live.pending") ?? [] { pending[p] = 0 }
        waiting = pending.count
    }

    // MARK: Connecting

    struct Problem: LocalizedError { let errorDescription: String? }

    func connect(_ typed: String) async throws {
        var s = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let u = URL(string: s), u.scheme == "https", let host = u.host(), host.contains("."), let base = URL(string: "https://" + host) else { throw Problem(errorDescription: "That is not a web address. It ends in workers.dev.") }
        busy = true; defer { busy = false }
        let phone = Vault.get("phone") ?? Vault.fresh(), read = Vault.get("read") ?? Vault.fresh()
        guard Vault.set("phone", phone), Vault.set("read", read) else { throw Problem(errorDescription: "The iPhone could not store the key safely. Try again.") }
        switch try await post(base, "claim", ["phone": phone, "read": read], key: nil) {
        case 200: break
        case 409: throw Problem(errorDescription: "That mailbox already belongs to another installation of Contour. Make a new one.")
        default: throw Problem(errorDescription: "That address did not answer like a Contour mailbox. Check it and try again.")
        }
        address = base; keep.set(base.absoluteString, forKey: "live.address"); keep.removeObject(forKey: "live.why"); problem = nil
        for p in await DocStore.shared.names() { mark(p) }
        store(); kick()
    }

    func newClaudeLink() async throws {
        guard let address, let phone = Vault.get("phone") else { return }
        let read = Vault.fresh()
        guard try await post(address, "rotate", ["read": read], key: phone) == 200, Vault.set("read", read) else { throw Problem(errorDescription: "The link could not be replaced. Try again.") }
        objectWillChange.send()
    }

    /// Wipes the mailbox and stops sending.
    func disconnect() async throws {
        guard let address else { return }
        // without its key, or when the mailbox no longer knows this iPhone or is gone, there is nothing left to erase from here
        guard let phone = Vault.get("phone") else { return forget() }
        let code: Int
        do { code = try await post(address, "erase", [String: String](), key: phone) } catch { throw Problem(errorDescription: "The mailbox could not be reached, so the online copy is still there. Try again, or turn the link off on this iPhone only.") }
        guard [200, 401, 404].contains(code) else { throw Problem(errorDescription: "The online copy could not be erased (\(code)). Try again, or turn the link off on this iPhone only.") }
        forget()
        if code == 401 { throw Problem(errorDescription: "The link is off. The mailbox no longer knew this iPhone, so nothing was erased there. You can delete the mailbox itself at Cloudflare.") }
    }

    /// A new iPhone gets the address from its backup, but never the keys. Then it has to be connected again.
    func check() { if address != nil, Vault.get("phone") == nil || Vault.get("read") == nil { forget(); problem = "The link is off: this iPhone does not have its keys, for example because it is new. Make a new mailbox below and connect it. The old one you can delete at Cloudflare."; keep.set(problem, forKey: "live.why") } }

    /// Stops sending and forgets the mailbox, without touching what is in it.
    func forget() {
        timer?.cancel(); self.address = nil; pending = [:]; store()
        for k in ["live.address", "live.sent", "live.fresh"] { keep.removeObject(forKey: k) }
        Vault.remove("phone"); Vault.remove("read"); lastSent = nil; problem = nil
    }

    // MARK: Sending

    private func mark(_ p: String) { count += 1; pending[p] = count }
    private func store() { keep.set(Array(pending.keys), forKey: "live.pending") }

    func changed(_ path: String) {
        guard connected, !path.hasPrefix("photos/") else { return }
        mark(path); store(); kick(after: 1)
    }

    func kick(after s: Double = 0) {
        // what is being sent goes on, and takes the new change along by itself
        guard connected, !pending.isEmpty, !sending else { return }
        timer?.cancel()
        timer = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { await flush() } }
    }

    private func flush() async {
        guard !sending, let address, let phone = Vault.get("phone") else { return }
        sending = true
        // iOS gives a little extra time after the app is left. When that is over the rest waits for the next visit.
        over = false
        extra = UIApplication.shared.beginBackgroundTask { [weak self] in self?.over = true; self?.rest() }
        defer { sending = false; rest(); if over || self.address != address, self.address != nil, !pending.isEmpty { again() } }
        var left = false
        defer { if left, problem == nil { problem = "The second by second detail of one very long activity is too large to send. Everything else is there." } }
        while !pending.isEmpty, self.address == address, !over {
            // Activities first, so Claude sees the list before the second by second detail.
            let order = pending.keys.sorted { ($0.hasPrefix("tracks/") ? 1 : 0, $0) < ($1.hasPrefix("tracks/") ? 1 : 0, $1) }
            var set: [String: String] = [:], del: [String] = [], took: [String: Int] = [:], size = 0, large = false
            for p in order {
                guard let text = try? await DocStore.shared.get(p) else { continue }
                if size > 0, size + text.utf8.count > 1_000_000 || took.count >= 300 { break }
                took[p] = pending[p]
                if text.isEmpty { del.append(p) } else if text.utf8.count < 1_900_000 { set[p] = text; size += text.utf8.count } else { large = true }
            }
            guard !took.isEmpty else { return }
            do {
                let code = try await post(address, "sync", Batch(set: set, del: del), key: phone)
                // turned off meanwhile: this answer says nothing any more
                guard self.address == address else { return }
                guard code == 200 else {
                    problem = code == 401 ? "The mailbox no longer accepts this iPhone. Turn the link off and connect it again." : "The mailbox answered with a problem (\(code)). Contour tries again."
                    return again()
                }
            } catch { guard self.address == address else { return }; problem = "Waiting for the internet."; return again() }
            for (p, n) in took where pending[p] == n { pending[p] = nil }
            store(); sent()
            if large { left = true }
        }
    }

    private var extra = UIBackgroundTaskIdentifier.invalid, over = false
    private func rest() { if extra != .invalid { UIApplication.shared.endBackgroundTask(extra); extra = .invalid } }
    private func again() { tries += 1; let s = min(300, 5 * pow(2, Double(min(tries, 6)))); timer = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { await flush() } } }
    private func sent() { tries = 0; problem = nil; lastSent = .now; keep.set(Date.now, forKey: "live.sent") }

    // MARK: While the app is closed

    /// A workout arrived while Contour is not on screen. Send it complete, and let the app file it when it is next opened.
    func sendRecent() async {
        // A locked iPhone cannot be read and there may be no internet. Then iOS is asked for another moment.
        if !(await trySendRecent()) {
            let r = BGAppRefreshTaskRequest(identifier: Self.later); r.earliestBeginDate = Date.now.addingTimeInterval(15 * 60)
            try? BGTaskScheduler.shared.submit(r)
        }
    }
    static let later = "contour.send"
    private func trySendRecent() async -> Bool {
        guard let address else { return true }
        guard let phone = Vault.get("phone"), let list = await HealthSync.shared.recent() else { return false }
        var set: [String: String] = [:]
        let gone = (try? await DocStore.shared.get("config/gone")) ?? ""
        for w in list {
            guard let a = await Maths.shared.activity(w.json) else { continue }
            // what the owner deleted does not go out again
            if !Merge.unwanted(gone: gone, runs: [w.id: a.run], keep: []).isEmpty { continue }
            set["fresh/" + w.id] = a.run
            if let t = a.track, t.utf8.count < 1_900_000 { set["freshtracks/" + w.id] = t }
        }
        guard !set.isEmpty else { return true }
        guard (try? await post(address, "sync", Batch(set: set, del: []), key: phone)) == 200 else { return false }
        keep.set(Array(Set((keep.stringArray(forKey: "live.fresh") ?? []) + set.keys)), forKey: "live.fresh")
        sent(); return true
    }

    /// The app has filed everything itself, so the background copies can go.
    func fullSyncDone() {
        for p in keep.stringArray(forKey: "live.fresh") ?? [] { mark(p) }
        keep.removeObject(forKey: "live.fresh"); store(); kick(after: 2)
    }

    // MARK: The network

    private struct Batch: Encodable { let set: [String: String], del: [String] }

    private func post(_ base: URL, _ path: String, _ body: some Encodable, key: String?) async throws -> Int {
        var q = URLRequest(url: base.appending(path: path), timeoutInterval: 25)
        q.httpMethod = "POST"; q.httpBody = try JSONEncoder().encode(body)
        q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key { q.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        let (_, r) = try await URLSession.shared.data(for: q)
        return (r as? HTTPURLResponse)?.statusCode ?? 0
    }
}

/// Runs web/core.js without a page, so a workout is worked out the same way in the background.
actor Maths {
    static let shared = Maths()
    private lazy var js: JSContext? = {
        guard let c = JSContext() else { return nil }
        for f in ["core", "native"] {
            guard let u = Bundle.main.url(forResource: f, withExtension: "js", subdirectory: "web"), let s = try? String(contentsOf: u, encoding: .utf8) else { return nil }
            c.evaluateScript(s, withSourceURL: u)
        }
        return c
    }()

    func activity(_ json: String) -> (run: String, track: String?)? {
        guard let s = js?.objectForKeyedSubscript("ContourHealth")?.invokeMethod("act", withArguments: [json]), s.isString,
              let o = try? JSONSerialization.jsonObject(with: Data(s.toString().utf8)) as? [String: Any], let r = o["run"], let run = text(r) else { return nil }
        return (run, o["track"].flatMap(text))
    }
    private func text(_ o: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
}

/// The two keys, in the iPhone's Keychain. They never go into a backup of another phone.
enum Vault {
    private static func query(_ k: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "contour.live", kSecAttrAccount: k] }

    static func fresh() -> String {
        var b = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, b.count, &b) == errSecSuccess)
        return Data(b).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func get(_ k: String) -> String? {
        var q = query(k); q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    static func set(_ k: String, _ v: String) -> Bool {
        remove(k)
        var q = query(k); q[kSecValueData] = Data(v.utf8); q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func remove(_ k: String) { SecItemDelete(query(k) as CFDictionary) }
}
