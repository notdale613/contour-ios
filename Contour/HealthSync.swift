import CoreLocation
import Foundation
import HealthKit

/// Reads workouts from Apple Health with everything recorded during them. Read only.
@MainActor
final class HealthSync {
    static let shared = HealthSync()
    struct Report: Codable, Sendable {
        var found = 0
        var locked = false
        var error: String?
        /// Workouts that could not be read this time.
        var missed = 0
        /// Workouts that were read but could not be filed this time.
        var unfiled = 0
    }

    private let store = HKHealthStore()
    private static let samples: [HKQuantityTypeIdentifier] = [
        .heartRate, .distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceDownhillSnowSports,
        .activeEnergyBurned, .stepCount, .runningPower, .cyclingPower, .restingHeartRate, .vo2Max, .heartRateVariabilitySDNN
    ]
    private var reads: Set<HKObjectType> {
        Set(Self.samples.map { HKQuantityType($0) as HKObjectType })
            .union([HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKCategoryType(.sleepAnalysis)])
    }

    /// Workouts already handed over. A recent one is looked at again, because the watch can send its route or heart rate later.
    private let memory = URL.applicationSupportDirectory.appending(path: "health-done.json")
    private lazy var done: Set<String> = (try? JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: memory))) ?? []
    private func remember() {
        try? FileManager.default.createDirectory(at: memory.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(done).write(to: memory, options: .atomic)
    }

    /// Every workout is handed over once more the next time.
    func forget() { done = []; remember() }

    /// The owner asked to look: everything is read again that may have been left out because a switch in Apple Health was off.
    var thorough = false
    /// Workouts that came without heart rate or without a route.
    private var thin: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "health.thin") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "health.thin") }
    }
    private nonisolated static func lacks(_ w: HKWorkout, _ d: [String: Any]) -> Bool {
        if (d["hr"] as? [Any])?.isEmpty ?? true { return true }
        let out = ["run", "walk", "hike", "ride"].contains(kind(w.workoutActivityType)) && (w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool) != true
        return out && ((d["route"] as? [Any])?.isEmpty ?? true)
    }

    func sync(workout: (String, Int, Int) async -> Bool, days: (String) async -> Bool) async -> Report {
        var report = Report()
        guard HKHealthStore.isHealthDataAvailable() else { report.error = "This device has no Apple Health."; return report }
        do {
            try await store.requestAuthorization(toShare: [], read: reads)
            let all = try await HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]).result(for: store)
            deliver()
            report.found = all.count
            let recent = Date.now.addingTimeInterval(-2 * 86400)
            let again = thorough, bare = thin; thorough = false
            let todo = all.filter { !done.contains($0.uuid.uuidString) || $0.endDate > recent || again && bare.contains($0.uuid.uuidString) }
            for (i, w) in todo.enumerated() {
                do {
                    let d = try await Self.whole(store, w), id = w.uuid.uuidString, less = d.less
                    if await workout(d.text, i + 1, todo.count) {
                        done.insert(id)
                        if less != thin.contains(id) { if less { thin.insert(id) } else { thin.remove(id) } }
                    } else { report.unfiled += 1 }
                } catch let e as HKError where e.code == .errorDatabaseInaccessible { throw e
                } catch { report.missed += 1 }
                if i % 20 == 19 { remember() }
            }
            remember()
            // (The name was "health.days" while sleep was kept in tenths of an hour: a new name reads the older nights once more, to the minute.)
            // All of it now and then, in between only the last weeks: older days hardly change.
            let keep = UserDefaults.standard, last = keep.object(forKey: "health.minutes") as? Date ?? .distantPast, known = Set(keep.stringArray(forKey: "health.kinds") ?? [])
            var whole = again || Date.now.timeIntervalSince(last) > 14 * 86400, read = try await Self.daily(store, back: whole ? 400 : 21)
            // a kind that was switched off before, like sleep, is read from the start
            if !whole, !Set(read.kinds).isSubset(of: known) { whole = true; read = try await Self.daily(store, back: 400) }
            if await days(read.text), whole { keep.set(Date.now, forKey: "health.minutes"); keep.set(read.kinds, forKey: "health.kinds") }
        } catch let e as HKError where e.code == .errorDatabaseInaccessible {
            remember(); report.locked = true
        } catch {
            remember(); report.error = error.localizedDescription
        }
        return report
    }

    /// The last two days, for sending while the app is in the background. Never asks for permission.
    func recent() async -> [(id: String, json: String)]? {
        let since = HKQuery.predicateForSamples(withStart: Date.now.addingTimeInterval(-2 * 86400), end: nil)
        guard HKHealthStore.isHealthDataAvailable(),
              let all = try? await HKSampleQueryDescriptor(predicates: [.workout(since)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 6).result(for: store) else { return nil }
        var out: [(id: String, json: String)] = []
        for w in all { guard let d = try? await Self.whole(store, w) else { return nil }; out.append((w.uuid.uuidString, d.text)) }
        return out
    }

    private var watching = false, dead = false, told: (@MainActor () async -> Void)?
    /// Apple Health wakes the app when a workout or its route arrives, also when Contour is closed.
    func watch(_ f: @escaping @MainActor () async -> Void) {
        guard !watching, HKHealthStore.isHealthDataAvailable() else { return }
        watching = true; told = f
        for type in [HKObjectType.workoutType(), HKSeriesType.workoutRoute()] as [HKSampleType] {
            store.execute(HKObserverQuery(sampleType: type, predicate: nil) { _, done, error in
                guard error == nil else { Task { @MainActor in self.dead = true }; return done() }
                Task { @MainActor in await f(); done() }
            })
        }
        deliver()
    }
    /// Works only once the owner has allowed Apple Health, so it is asked again after every look.
    func deliver() {
        // it was started before the owner had allowed anything, and then it stays silent
        if dead, let told { dead = false; watching = false; watch(told); return }
        for type in [HKObjectType.workoutType(), HKSeriesType.workoutRoute()] as [HKSampleType] {
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
        }
    }

    private nonisolated static func json(_ o: [String: Any]) throws -> String {
        guard JSONSerialization.isValidJSONObject(o) else { throw CocoaError(.coderInvalidValue) }
        return String(decoding: try JSONSerialization.data(withJSONObject: o), as: UTF8.self)
    }

    private nonisolated static func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }

    private nonisolated static func local(_ d: Date, _ format: String, _ zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone; f.dateFormat = format
        return f.string(from: d)
    }

    // MARK: One workout

    /// One workout as text, and whether something is missing from it. Away from the screen's thread: a long run has many thousands of readings.
    private nonisolated static func whole(_ store: HKHealthStore, _ w: HKWorkout) async throws -> (text: String, less: Bool) {
        let d = try await detail(store, w); return (try json(d), lacks(w, d))
    }

    private nonisolated static func detail(_ store: HKHealthStore, _ w: HKWorkout) async throws -> [String: Any] {
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let meta = w.metadata ?? [:]
        let zone = (meta[HKMetadataKeyTimeZone] as? String).flatMap(TimeZone.init(identifier:)) ?? .current
        var info: [String: Any] = [
            "t0": ms(w.startDate), "t1": ms(w.endDate), "sec": w.duration, "kind": kind(w.workoutActivityType),
            "from": String(w.sourceRevision.source.name.prefix(60)),
            "day": local(w.startDate, "yyyy-MM-dd", zone), "time": local(w.startDate, "HH:mm", zone)
        ]
        func put(_ k: String, _ v: Double?) { if let v, v.isFinite { info[k] = v } }
        for t in [HKQuantityTypeIdentifier.distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceDownhillSnowSports] where info["dist"] == nil {
            put("dist", w.statistics(for: HKQuantityType(t))?.sumQuantity()?.doubleValue(for: .meter()))
        }
        put("cal", w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()))
        let beat = w.statistics(for: HKQuantityType(.heartRate))
        put("hr", beat?.averageQuantity()?.doubleValue(for: perMinute).rounded())
        put("max", beat?.maximumQuantity()?.doubleValue(for: perMinute).rounded())
        put("elev", (meta[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()))
        put("temp", (meta[HKMetadataKeyWeatherTemperature] as? HKQuantity)?.doubleValue(for: .degreeCelsius()))
        put("hum", (meta[HKMetadataKeyWeatherHumidity] as? HKQuantity)?.doubleValue(for: .percent()))

        let heart = try await series(store, .heartRate, w, perMinute).map { [$0.a, $0.v.rounded()] }
        let far = try await series(store, .distanceWalkingRunning, w, .meter()).map { [$0.a, $0.b, $0.v, $0.from] as [Any] }
        let steps = try await series(store, .stepCount, w, .count()).map { [$0.a, $0.b, $0.v] }
        let power = try await series(store, w.workoutActivityType == .cycling ? .cyclingPower : .runningPower, w, .watt()).filter { $0.v > 0 }.map { [$0.a, $0.v] }
        let events = (w.workoutEvents ?? []).filter { $0.type == .lap || $0.type == .segment }.map {
            ["a": ms($0.dateInterval.start), "b": ms($0.dateInterval.end), "lap": $0.type == .lap] as [String: Any]
        }
        let legs = w.workoutActivities.compactMap { a -> [String: Any]? in
            guard let end = a.endDate, end > a.startDate else { return nil }
            return ["a": ms(a.startDate), "b": ms(end)]
        }
        return ["info": info, "route": try await route(store, w), "hr": heart, "dist": far, "steps": steps, "pow": power, "ev": events, "legs": legs]
    }

    private struct Point { let a, b, v: Double; let from: String }

    /// Every reading, also the ones Apple Health has packed together into one sample.
    private nonisolated static func series(_ store: HKHealthStore, _ id: HKQuantityTypeIdentifier, _ w: HKWorkout, _ unit: HKUnit) async throws -> [Point] {
        let during = HKQuery.predicateForSamples(withStart: w.startDate, end: w.endDate)
        let q = HKQuantitySeriesSampleQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: during), options: [.includeSample])
        var out: [Point] = []
        for try await r in q.results(for: store) {
            let v = r.quantity.doubleValue(for: unit)
            if v.isFinite { out.append(Point(a: ms(r.dateInterval.start), b: ms(r.dateInterval.end), v: v, from: String((r.sample?.sourceRevision.source.name ?? "").prefix(60)))) }
        }
        return out
    }

    private nonisolated static func route(_ store: HKHealthStore, _ w: HKWorkout) async throws -> [[Double]] {
        let found = try await HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForObjects(from: w))], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
        var out: [[Double]] = []
        for r in found {
            for try await p in HKWorkoutRouteQueryDescriptor(r).results(for: store) where p.horizontalAccuracy >= 0 {
                let row = [ms(p.timestamp), p.coordinate.latitude, p.coordinate.longitude, p.altitude]
                if row.allSatisfy(\.isFinite) { out.append(row) }
            }
        }
        return out
    }

    // MARK: Daily numbers

    /// Away from the screen's thread: a watch worn at night makes thousands of readings.
    private nonisolated static func daily(_ store: HKHealthStore, back: Int) async throws -> (text: String, kinds: [String]) {
        let start = Calendar.current.startOfDay(for: Date.now.addingTimeInterval(-Double(back) * 86400))
        // one night more, so the sleep of the first day is whole
        let since = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-86400), end: nil)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        func values(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit) async throws -> [[Any]] {
            try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id), predicate: since)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
                .filter { $0.startDate >= start }.map { [f.string(from: $0.startDate), $0.quantity.doubleValue(for: unit)] }
        }
        func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let nights = try await HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: since)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
            .filter { asleep.contains($0.value) }.map { [ms($0.startDate), ms($0.endDate), f.string(from: $0.endDate)] as [Any] }
        let all: [String: Any] = [
            "rhr": try await values(.restingHeartRate, HKUnit.count().unitDivided(by: .minute())),
            "vo2": try await values(.vo2Max, HKUnit(from: "ml/kg*min")),
            "hrv": try await values(.heartRateVariabilitySDNN, .secondUnit(with: .milli)),
            // the first night is whole only with its part before midnight, so the days to keep are told apart from the readings
            "sleep": nights, "from": f.string(from: start)
        ]
        guard JSONSerialization.isValidJSONObject(all) else { throw CocoaError(.coderInvalidValue) }
        return (String(decoding: try JSONSerialization.data(withJSONObject: all), as: UTF8.self), all.filter { !(($0.value as? [Any])?.isEmpty ?? true) }.map(\.key))
    }

    private nonisolated static func kind(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .running: "run"
        case .walking: "walk"
        case .hiking: "hike"
        case .cycling: "ride"
        case .swimming: "swim"
        case .soccer: "soccer"
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining: "strength"
        default: "other"
        }
    }
}
