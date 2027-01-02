import SwiftUI
import WebKit
import UniformTypeIdentifiers

/// Shows the screens in `web/` and answers what they ask for (see web/native.js).
@MainActor
final class WebHost: NSObject, ObservableObject {
    static let shared = WebHost()
    let view: WKWebView
    /// Where the web page is, for example "gallery".
    @Published private(set) var at = "runs"
    @Published private(set) var healthStatus = ""
    private let docs = DocStore.shared
    private let health = HealthSync.shared

    override init() {
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(BundleFiles(), forURLScheme: BundleFiles.scheme)
        c.allowsInlineMediaPlayback = true
        view = WKWebView(frame: .zero, configuration: c)
        super.init()
        c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "contour")
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.bounces = false
        view.allowsLinkPreview = false
        #if DEBUG
        view.isInspectable = true
        #endif
        load()
    }

    private func load() { view.load(URLRequest(url: URL(string: BundleFiles.scheme + "://app/index.html")!)) }

    /// The app came to the front: look for new workouts.
    func wake() { view.evaluateJavaScript("window.contourHost && contourHost.wake()", completionHandler: nil) }

    private func answer(_ m: [String: Any]) async throws -> Any {
        let path = m["path"] as? String ?? "", text = m["text"] as? String ?? ""
        switch m["op"] as? String {
        case "all": return try await docs.all()
        case "get": return try await docs.get(path)
        case "set": try await docs.set(path, text); return true
        case "del": try await docs.delete(path); return true
        case "copy": UIPasteboard.general.string = text; return true
        case "paste": return UIPasteboard.general.string ?? ""
        case "share": return try await share(m)
        case "status": healthStatus = text; return true
        case "at": at = text; return true
        case "again": health.forget(); return true
        case "sync": return try await sync()
        default: throw CocoaError(.featureUnsupported)
        }
    }

    /// Opens one of the web pages. `bare` hides its own title row, because the native bar shows it.
    func open(_ hash: String, bare: Bool) {
        at = hash
        view.evaluateJavaScript("document.documentElement.classList.toggle('bare', \(bare)); location.hash = '\(hash.filter { $0.isLetter || $0.isNumber || "-_".contains($0) })'; scrollTo(0, 0)", completionHandler: nil)
    }

    /// Brings one part of a long page into view, once the page is there.
    func scroll(to id: String) { view.evaluateJavaScript("setTimeout(() => document.getElementById('\(id)')?.scrollIntoView({ block: 'center' }), 350)", completionHandler: nil) }

    /// A page reached from inside another one needs its own title row, for its back button.
    func showTitle(_ on: Bool) { view.evaluateJavaScript("document.documentElement.classList.toggle('bare', \(!on))", completionHandler: nil) }

    func lookNow() { health.thorough = true; view.evaluateJavaScript("window.contourHost && void contourHost.look()", completionHandler: nil) }

    /// Deleted workouts that are still in Apple Health come in again.
    func revive() async -> Bool { await engine("return await contourHost.revive()", [:], 20) }

    /// Changes a document through the page, so both sides stay the same.
    func save(_ path: String, _ text: String) async -> Bool {
        if await engine("return await contourHost.save(p, t)", ["p": path, "t": text]) { return true }
        do { try await docs.set(path, text) } catch { return false }
        load(); return true
    }

    /// While a backup is put back, workouts from Apple Health wait. Without a word for a minute they go on by themselves.
    func hold(_ on: Bool) async { _ = await engine("return await contourHost.hold(on)", ["on": on], 20) }

    /// Writes a document only when it is still what was read before.
    func swap(_ path: String, _ was: String, _ text: String) async -> Bool {
        if await engine("return await contourHost.swap(p, w, t)", ["p": path, "w": was, "t": text], 20) { return true }
        // the page did not answer: written here, if nothing has changed
        guard let now = try? await docs.get(path), now == was else { return false }
        do { try await docs.set(path, text) } catch { return false }
        load(); return true
    }

    /// Changes only these fields, on what is stored at that very moment (NSNull removes one).
    func edit(_ path: String, _ change: [String: Any]) async -> Bool {
        guard let d = try? JSONSerialization.data(withJSONObject: change) else { return false }
        if await engine("return await contourHost.edit(p, t)", ["p": path, "t": String(decoding: d, as: UTF8.self)]) { return true }
        guard let was = try? await docs.get(path), var o = (try? JSONSerialization.jsonObject(with: Data(was.utf8))) as? [String: Any] else { return false }
        for (k, v) in change { if v is NSNull { o[k] = nil } else { o[k] = v } }
        guard let new = try? JSONSerialization.data(withJSONObject: o) else { return false }
        do { try await docs.set(path, String(decoding: new, as: UTF8.self)) } catch { return false }
        load(); return true
    }

    func remove(_ path: String) async -> Bool {
        if await engine("return await contourHost.remove(p)", ["p": path]) { return true }
        do { try await docs.delete(path) } catch { return false }
        load(); return true
    }

    /// Asks the page to do it. When it cannot, or does not answer within eight seconds, the app writes the file itself and the page starts again.
    private func engine(_ code: String, _ with: [String: Any], _ most: Int = 8) async -> Bool {
        let once = Once()
        return await withCheckedContinuation { done in
            view.callAsyncJavaScript(code, arguments: with, in: nil, in: .page) { r in
                guard once.first() else { return }
                if case .success(let v) = r { done.resume(returning: v as? Bool ?? false) } else { done.resume(returning: false) }
            }
            Task { try? await Task.sleep(for: .seconds(most)); if once.first() { Self.slow(); done.resume(returning: false) } }
        }
    }
    @MainActor private final class Once { private var over = false; func first() -> Bool { defer { over = true }; return !over } }
    private static func slow() {
        #if DEBUG
        Demo.note("The page did not answer a save in time")
        #endif
    }

    /// Deletes an activity with everything that belongs to it, and remembers that, so Apple Health does not bring it back.
    func drop(_ id: String) async -> Bool {
        await engine("return await contourHost.drop(id)", ["id": id], 20)
    }

    /// Opens the tools of an activity: cutting it, photos, shoes, date and kind.
    func tools(_ id: String) async -> Bool {
        let r = try? await view.callAsyncJavaScript("return await contourHost.tools(id, temp)", arguments: ["id": id, "temp": Units.fahrenheit ? "f" : "c"], in: nil, contentWorld: .page)
        return (r as? Bool) ?? false
    }

    // MARK: Apple Health

    private func sync() async throws -> String {
        #if DEBUG
        if Demo.on { return #"{"found":\#(Demo.count),"locked":false}"# }
        #endif
        let r = await health.sync(
            workout: { [weak self] json, i, n in await self?.hand("add", json, i, n) ?? false },
            days: { [weak self] json in await self?.hand("days", json, 0, 0) ?? false })
        if r.error == nil, r.missed == 0, r.unfiled == 0, !r.locked { LiveLink.shared.fullSyncDone() }
        return String(decoding: try JSONEncoder().encode(r), as: UTF8.self)
    }

    private func hand(_ f: String, _ json: String, _ i: Int, _ n: Int) async -> Bool {
        let r = try? await view.callAsyncJavaScript("return await contourHost[f](json, i, n)", arguments: ["f": f, "json": json, "i": i, "n": n], in: nil, contentWorld: .page)
        return (r as? Bool) ?? false
    }

    // MARK: Sharing

    /// Apple's share sheet for texts and pictures.
    func hand(_ items: [Any]) {
        guard !items.isEmpty, var top = view.window?.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        top.present(UIActivityViewController(activityItems: items, applicationActivities: nil), animated: true)
    }

    private func share(_ m: [String: Any]) async throws -> Bool {
        var items: [Any] = []
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        for f in m["files"] as? [[String: String]] ?? [] {
            guard let d = Data(base64Encoded: f["data"] ?? "") else { continue }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let name = (f["name"] ?? "").replacingOccurrences(of: "/", with: "-")
            let u = dir.appending(path: name.isEmpty ? "Contour" : name)
            try d.write(to: u); items.append(u)
        }
        if let t = m["text"] as? String, !t.isEmpty { items.append(t) }
        if let s = m["url"] as? String, let u = URL(string: s) { items.append(u) }
        guard !items.isEmpty, let top = view.window?.rootViewController else { return false }
        return await withCheckedContinuation { done in
            let s = UIActivityViewController(activityItems: items, applicationActivities: nil)
            s.completionWithItemsHandler = { _, ok, _, _ in
                try? FileManager.default.removeItem(at: dir)
                done.resume(returning: ok)
            }
            (top.presentedViewController ?? top).present(s, animated: true)
        }
    }
}

extension WebHost: WKScriptMessageHandlerWithReply {
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.protocol == BundleFiles.scheme,
              let m = message.body as? [String: Any] else { return replyHandler(nil, "Not allowed") }
        Task {
            do { replyHandler(try await answer(m), nil) } catch { replyHandler(nil, error.localizedDescription) }
        }
    }
}

extension WebHost: WKNavigationDelegate, WKUIDelegate {
    func webView(_ v: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url else { return decisionHandler(.cancel) }
        if u.scheme == BundleFiles.scheme || u.scheme == "about" || u.scheme == "blob" || u.scheme == "data" { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        outside(u)
    }

    func webView(_ v: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { outside(u) }
        return nil
    }

    // iOS can stop a page that sat in the background for long. Start it again.
    func webViewWebContentProcessDidTerminate(_ v: WKWebView) { load() }

    private func outside(_ u: URL) {
        if ["http", "https"].contains(u.scheme?.lowercased()) { UIApplication.shared.open(u) }
    }
}

/// Serves the files in the app's `web` folder at contour-app://app/.
final class BundleFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "contour-app"

    func webView(_ v: WKWebView, start task: any WKURLSchemeTask) {
        let root = Bundle.main.bundleURL.appending(path: "web").standardizedFileURL
        guard let u = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        let f = root.appending(path: u.path == "/" ? "index.html" : String(u.path.dropFirst())).standardizedFileURL
        guard f.path.hasPrefix(root.path + "/"), let d = try? Data(contentsOf: f) else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
        let mime = UTType(filenameExtension: f.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let head = ["Content-Type": mime.hasPrefix("text/") ? mime + "; charset=utf-8" : mime, "Content-Length": String(d.count), "Cache-Control": "no-store"]
        task.didReceive(HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: head)!)
        task.didReceive(d)
        task.didFinish()
    }

    func webView(_ v: WKWebView, stop task: any WKURLSchemeTask) {}
}
