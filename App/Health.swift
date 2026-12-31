import Foundation
import HealthKit

/// Legge e scrive in Salute. Se l'app è firmata senza il permesso Salute, ogni richiesta fallisce
/// con un messaggio e il resto di Jarvis continua a funzionare.
enum JarvisHealth {
    private static let store = HKHealthStore()

    private static let bodyTypes: [(String, HKQuantityTypeIdentifier, HKUnit, Double)] = [
        ("kg", .bodyMass, .gramUnit(with: .kilo), 1),
        ("fat", .bodyFatPercentage, .percent(), 100),
        ("lean", .leanBodyMass, .gramUnit(with: .kilo), 1),
        ("bmi", .bodyMassIndex, .count(), 1)
    ]
    private static let foodTypes: [(String, HKQuantityTypeIdentifier, HKUnit)] = [
        ("kcal", .dietaryEnergyConsumed, .kilocalorie()),
        ("protein", .dietaryProtein, .gram()),
        ("carbs", .dietaryCarbohydrates, .gram()),
        ("fat", .dietaryFatTotal, .gram()),
        ("fiber", .dietaryFiber, .gram()),
        ("water", .dietaryWater, .literUnit(with: .milli))
    ]

    static func handle(_ body: [String: Any], reply: @escaping (Any?, String?) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { reply(nil, "Salute non disponibile"); return }
        Task { @MainActor in
            do { reply(try await run(body), nil) } catch { reply(nil, error.localizedDescription) }
        }
    }

    private static func run(_ b: [String: Any]) async throws -> [String: Any] {
        switch b["op"] as? String ?? "" {
        case "ask":
            try await ask()
            return ["ok": true]
        case "read":
            return try await read(days: min(365, max(1, Int(num(b["days"])))))
        case "weight", "body":
            try await replace(day: b["date"], bodyTypes.compactMap { k, id, unit, scale in
                let v = num(b[k]); return v > 0 ? (id, unit, v / scale) : nil
            })
        case "food":
            try await replace(day: b["date"], foodTypes.compactMap { k, id, unit in
                let v = num(b[k]); return v > 0 ? (id, unit, v) : nil
            }, clear: foodTypes.map { $0.1 })
        case "workout":
            try await workout(b)
        default:
            throw NSError(domain: "Jarvis", code: 1, userInfo: [NSLocalizedDescriptionKey: "Richiesta sconosciuta"])
        }
        return ["ok": true]
    }

    private static func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }

    private static func ask() async throws {
        let written = Set((bodyTypes.map { $0.1 } + foodTypes.map { $0.1 }).map { HKQuantityType($0) as HKSampleType } + [HKObjectType.workoutType()])
        let read = Set(bodyTypes.map { HKQuantityType($0.1) as HKObjectType }
            + [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.activeEnergyBurned),
               HKQuantityType(.restingHeartRate), HKObjectType.workoutType()])
        try await store.requestAuthorization(toShare: written, read: read)
    }

    // MARK: Lettura

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ options: HKStatisticsOptions, from start: Date) async -> [String: Double] {
        await withCheckedContinuation { done in
            let q = HKStatisticsCollectionQuery(
                quantityType: HKQuantityType(id),
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: nil),
                options: options, anchorDate: start, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, result, _ in
                var out: [String: Double] = [:]
                result?.enumerateStatistics(from: start, to: Date()) { s, _ in
                    let v = options.contains(.cumulativeSum) ? s.sumQuantity()
                        : options.contains(.mostRecent) ? s.mostRecentQuantity() : s.averageQuantity()
                    if let v { out[dayFormat.string(from: s.startDate)] = v.doubleValue(for: unit) }
                }
                done.resume(returning: out)
            }
            store.execute(q)
        }
    }

    private static func read(days: Int) async throws -> [String: Any] {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date()))!

        var body: [String: [String: Double]] = [:]
        for (key, id, unit, scale) in bodyTypes {
            for (d, v) in await daily(id, unit, .mostRecent, from: start) { body[d, default: [:]][key] = v * scale }
        }
        let steps = await daily(.stepCount, .count(), .cumulativeSum, from: start)
        let km = await daily(.distanceWalkingRunning, .meterUnit(with: .kilo), .cumulativeSum, from: start)
        let kcal = await daily(.activeEnergyBurned, .kilocalorie(), .cumulativeSum, from: start)
        let rhr = await daily(.restingHeartRate, HKUnit.count().unitDivided(by: .minute()), .discreteAverage, from: start)

        let workouts: [HKWorkout] = await withCheckedContinuation { done in
            let mine = HKQuery.predicateForObjects(from: HKSource.default())
            let p = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForSamples(withStart: start, end: nil),
                NSCompoundPredicate(notPredicateWithSubpredicate: mine)   // quelli scritti da Jarvis li ha già
            ])
            store.execute(HKSampleQuery(sampleType: .workoutType(), predicate: p, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                done.resume(returning: (s as? [HKWorkout]) ?? [])
            })
        }

        return [
            "items": body.keys.sorted().map { d -> [String: Any] in
                var x: [String: Any] = ["date": d]
                body[d]?.forEach { x[$0.key] = $0.value }
                return x
            },
            "days": Set(steps.keys).union(km.keys).union(kcal.keys).union(rhr.keys).sorted().map { d -> [String: Any] in
                ["d": d, "steps": (steps[d] ?? 0).rounded(), "km": km[d] ?? 0, "kcal": (kcal[d] ?? 0).rounded(), "rhr": (rhr[d] ?? 0).rounded()]
            },
            "workouts": workouts.map { w -> [String: Any] in
                let dist = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo))
                    ?? w.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo)) ?? 0
                let energy = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                return ["id": w.uuid.uuidString, "start": w.startDate.timeIntervalSince1970 * 1000, "end": w.endDate.timeIntervalSince1970 * 1000,
                        "name": name(w.workoutActivityType), "km": dist, "kcal": energy.rounded()]
            }
        ]
    }

    private static func name(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .walking: return "Camminata"
        case .running: return "Corsa"
        case .cycling: return "Bici"
        case .swimming: return "Nuoto"
        case .hiking: return "Escursione"
        case .yoga: return "Yoga"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Pesi"
        case .highIntensityIntervalTraining: return "HIIT"
        case .rowing: return "Vogatore"
        case .elliptical: return "Ellittica"
        case .tennis: return "Tennis"
        case .soccer: return "Calcio"
        default: return "Allenamento"
        }
    }

    // MARK: Scrittura

    /// Sostituisce i valori che Jarvis aveva già scritto quel giorno, così non si sommano.
    private static func replace(day: Any?, _ values: [(HKQuantityTypeIdentifier, HKUnit, Double)], clear: [HKQuantityTypeIdentifier]? = nil) async throws {
        guard let s = day as? String, let start = dayFormat.date(from: s) else { return }
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        let when = cal.isDateInToday(start) ? Date() : cal.date(byAdding: .hour, value: 12, to: start)!
        let p = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate),
            HKQuery.predicateForObjects(from: HKSource.default())
        ])
        for id in clear ?? values.map({ $0.0 }) {
            _ = try? await store.deleteObjects(of: HKQuantityType(id), predicate: p)
        }
        // un permesso negato su una voce non deve bloccare le altre
        var last: Error?
        for (id, unit, v) in values {
            do {
                try await store.save(HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: v), start: when, end: when))
            } catch { last = error }
        }
        if let last { throw last }
    }

    private static func workout(_ b: [String: Any]) async throws {
        let start = Date(timeIntervalSince1970: num(b["start"]) / 1000), end = Date(timeIntervalSince1970: num(b["end"]) / 1000)
        guard end > start else { return }
        let c = HKWorkoutConfiguration()
        c.activityType = (b["kind"] as? String) == "circuit" ? .highIntensityIntervalTraining : .traditionalStrengthTraining
        c.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: c, device: .local())
        try await builder.beginCollection(at: start)
        var meta: [String: Any] = [HKMetadataKeyWorkoutBrandName: (b["name"] as? String) ?? "Allenamento"]
        if let id = b["id"] as? String, !id.isEmpty {
            meta[HKMetadataKeySyncIdentifier] = "jarvis-" + id
            meta[HKMetadataKeySyncVersion] = 1
        }
        try await builder.addMetadata(meta)
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }
}
