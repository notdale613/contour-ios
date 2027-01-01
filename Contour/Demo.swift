#if DEBUG
import UIKit

private enum Freeze {
    static let file = open(FileManager.default.temporaryDirectory.appending(path: "contour-frozen.txt").path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
}

/// An invented log for tests and screenshots: start the app with "-demo". It lives in a temporary folder and never touches Apple Health.
enum Demo {
    static let on = ProcessInfo.processInfo.arguments.contains("-demo")
    /// A test that freezes the app stops after a minute and a half; the crash report says where. Nothing may look inside before that: looking can itself hold the app.
    static func guardFreezes() {
        guard on else { return }
        let main = pthread_mach_thread_np(pthread_self())
        note("the watch began")
        Thread.detachNewThread {
            while true {
                let answer = DispatchSemaphore(value: 0), was = worked(main), from = Date.now
                DispatchQueue.main.async { answer.signal() }
                if answer.wait(timeout: .now() + 90) != .success {
                    // hardly any work in all that time means it was waiting for the Mac, a lot means the app went round in circles
                    note(String(format: "FROZEN for %.0f s, in which the main thread worked %.1f s", Date.now.timeIntervalSince(from), worked(main) - was))
                    fatalError("The app was frozen")
                }
                let took = Date.now.timeIntervalSince(from)
                if took > 8 { note(String(format: "held up for %.0f s, in which the main thread worked %.1f s", took, worked(main) - was)) }
                Thread.sleep(forTimeInterval: 1)
            }
        }
    }
    /// How many seconds of work a thread has done so far.
    private static func worked(_ thread: mach_port_t) -> Double {
        var info = thread_basic_info(), n = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
        let size = Int(n)
        let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: size) { thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &n) } }
        guard ok == KERN_SUCCESS else { return -1 }
        return Double(info.user_time.seconds + info.system_time.seconds) + Double(info.user_time.microseconds + info.system_time.microseconds) / 1_000_000
    }
    static func note(_ t: String) { guard on else { return }; let b = Array((t + "\n").utf8); _ = write(Freeze.file, b, b.count) }
    /// "-busy": workouts keep coming in, as during a first import.
    static func busy() {
        guard ProcessInfo.processInfo.arguments.contains("-busy") else { return }
        Task {
            for i in 0..<60 {
                try? await Task.sleep(for: .seconds(1))
                let day = Day.text(Day.add(.now, -150 - i))
                try? await DocStore.shared.set("runs/late\(i)", "{\"day\":\"\(day)\",\"kind\":\"walk\",\"dist\":2000,\"sec\":1500,\"time\":\"09:00\"}")
            }
        }
    }
    static var count: Int { weeks.count * 2 + 120 }
    private static let weeks = [21, 13, 7.5, 10.5, 13.8, 6, 4.2, 7.4, 8.8, 12, 19.2, 6.52]

    static func fill() -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "demo-log", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: root)
        func put(_ path: String, _ o: [String: Any]) {
            let f = root.appending(path: path + ".json")
            try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONSerialization.data(withJSONObject: o).write(to: f)
        }
        let mi = 1609.344, now = Date.now, monday = Day.monday(now), today = Day.text(now), watch = "Apple Watch Series 9"
        let ahead = Calendar.current.dateComponents([.day], from: monday, to: now).day ?? 0
        put("config/main", ["name": "Demo R.", "unit": "mi", "goal": 14340, "max": 190, "rest": 58, "z": [120, 145, 160, 175], "race": Day.text(Day.add(now, 78)), "weekN": 4,
                            "shoe": "s1", "shoes": [["id": "s1", "name": "Daily trainers", "since": Day.text(Day.add(now, -60)), "start": 40000]]])
        func run(_ id: String, _ day: String, _ kind: String, _ miles: Double, _ sec: Double, _ time: String, _ more: [String: Any] = [:]) {
            var o: [String: Any] = ["day": day, "kind": kind, "dist": miles * mi, "sec": sec, "time": time, "from": watch, "hr": 141, "max": 163, "cal": Int(sec / 7), "title": ""]
            o.merge(more) { $1 }; put("runs/" + id, o)
        }
        for (i, m) in weeks.dropLast().enumerated() {
            let a = Day.add(monday, -7 * (11 - i))
            run("w\(i)a", Day.text(Day.add(a, 1)), "run", m / 2, m * 290, "08:00", ["elev": 60, "shoe": "s1"]); run("w\(i)b", Day.text(Day.add(a, 4)), "run", m / 2, m * 295, "07:40", ["elev": 55, "shoe": "s1"])
        }
        run("fast", Day.text(Day.add(now, -9)), "run", 3.4, 1790, "18:10", ["best": ["400 m": 98, "1 km": 312, "1 mile": 512, "5K": 1641], "elev": 21])
        run("next", Day.text(Day.add(now, -44)), "run", 3.3, 1960, "18:10", ["best": ["400 m": 108, "1 km": 339, "1 mile": 551, "5K": 1822], "elev": 18])
        // this week: a route, weights, a walk and weights again
        let route = (0...80).map { i -> (Double, Double) in let a = Double(i) / 80 * 2 * .pi; let la: Double = 0.0085 * sin(a) + 0.002 * sin(3 * a), lo: Double = 0.0115 * cos(a) + 0.0016 * cos(2 * a); return (51.5073 + la, -0.1657 + lo) }
        let line = route.map { String(format: "%.5f,%.5f", $0.0, $0.1) }.joined(separator: " ")
        let zones = ["a": 128, "s": (0..<36).map { 40 + 60 * sin(Double($0) / 11) }.map { Int($0) }] as [String: Any]
        if ahead > 2 { run("week1", Day.text(Day.add(now, -3)), "run", 3.4, 2160, "13:56", ["line": line, "elev": 64, "hz": zones, "steps": 5630, "shoe": "s1", "best": ["400 m": 121, "1 km": 371, "1 mile": 603]]) }
        if ahead > 1 { run("week2", Day.text(Day.add(now, -2)), "strength", 0, 3020, "13:10", ["hr": 112, "mus": ["legs", "glutes", "core"]]) }
        if true { run("week3", Day.text(Day.add(now, -1)), "walk", 1.2, 1500, "10:20", ["ph": ["demo0", "demo1", "demo2"]]); run("week3b", Day.text(Day.add(now, -1)), "run", 3.12, 1985, "08:20", ["line": line, "elev": 48, "shoe": "s1"]) }
        run("today", today, "strength", 0, 3127, "00:01", ["hr": 112, "max": 151, "cal": 362, "mus": ["chest", "shoulders", "arms"]])
        for i in 0..<118 { run("o\(i)", Day.text(Day.add(monday, -84 - i % 56)), i % 9 == 0 ? "strength" : "walk", i % 9 == 0 ? 0 : 2.1, 1700, "") }
        let n = 220, t = (0..<n).map { Double($0) * 2160 / Double(n - 1) }
        let far: [Double] = t.map { (x: Double) -> Double in max(0, x / 2160 * 3.4 * mi + 40 * sin(x / 160)) }
        let beat: [Int] = t.map { (x: Double) -> Int in Int(134 + 14 * sin(x / 310) + min(20, x / 90)) }
        let hill: [Double] = t.map { (x: Double) -> Double in 760 + 22 * sin(x / 420) + 6 * sin(x / 97) }
        let track: [String: Any] = ["t": t, "d": far, "h": beat, "e": hill]
        for id in ["week1", "week3b"] { put("tracks/" + id, track) }
        for (k, c) in [UIColor.systemTeal, .systemIndigo, .systemOrange].enumerated() {
            let p = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 600)).image { g in c.setFill(); g.fill(CGRect(x: 0, y: 0, width: 600, height: 600)); UIColor.white.withAlphaComponent(0.4).setFill(); g.cgContext.fillEllipse(in: CGRect(x: 120 + k * 60, y: 160, width: 260, height: 260)) }
            put("photos/demo\(k)", ["d": "data:image/jpeg;base64," + (p.jpegData(compressionQuality: 0.7) ?? Data()).base64EncodedString()])
        }
        put("health/2026", ["days": Dictionary(uniqueKeysWithValues: (0..<30).map { i in (Day.text(Day.add(now, -i)), ["sleep": 6.6 + Double(i % 5) / 3, "rhr": 57 + i % 4, "hrv": 48 + i % 13, "vo2": 44.2] as [String: Any]) })])
        put("plan/g1", ["day": Day.text(Day.add(now, 1)), "title": "Easy run", "dist": 3 * mi, "note": "Keep it relaxed."])
        return root
    }
}
#endif
