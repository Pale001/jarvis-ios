import Foundation
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
#endif

/// Sveglie vere di iOS (AlarmKit, iOS 26+): suonano come quelle dell'Orologio,
/// anche con il silenzioso e con la modalità Full Immersion.
enum JarvisAlarms {
    private static let mapKey = "alarmIDs"

    static func uuid(for jarvisID: String) -> UUID? {
        guard let s = (UserDefaults.standard.dictionary(forKey: mapKey) as? [String: String])?[jarvisID] else { return nil }
        return UUID(uuidString: s)
    }

    static func remember(_ uuid: UUID?, for jarvisID: String) {
        var map = (UserDefaults.standard.dictionary(forKey: mapKey) as? [String: String]) ?? [:]
        map[jarvisID] = uuid?.uuidString
        UserDefaults.standard.set(map, forKey: mapKey)
    }

    /// body: id, label, e "time" ("07:30") con "days" (["1".."7"], 1 = lunedì) oppure "fireIn" (secondi).
    static func handle(_ body: [String: Any], reply: @escaping (Any?, String?) -> Void) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { @MainActor in
                do {
                    let result = try await schedule(body)
                    reply(result, nil)
                } catch {
                    reply(["ok": false, "reason": error.localizedDescription], nil)
                }
            }
            return
        }
        #endif
        reply(["ok": false, "reason": "Serve iOS 26"], nil)
    }

    #if canImport(AlarmKit)
    struct Meta: AlarmMetadata {}

    @available(iOS 26.0, *)
    @MainActor
    private static func schedule(_ body: [String: Any]) async throws -> [String: Any] {
        let manager = AlarmManager.shared
        var state = manager.authorizationState
        if state == .notDetermined { state = try await manager.requestAuthorization() }
        guard state == .authorized else {
            return ["ok": false, "reason": "permesso"]
        }

        let jarvisID = body["id"] as? String ?? UUID().uuidString
        let label = (body["label"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Jarvis"

        // Se la sveglia esisteva già, la sostituiamo.
        if let old = uuid(for: jarvisID) {
            try? manager.cancel(id: old)
            remember(nil, for: jarvisID)
        }
        if body["cancel"] as? Bool == true {
            return ["ok": true, "cancelled": true]
        }

        let schedule: Alarm.Schedule
        if let seconds = body["fireIn"] as? Double {
            schedule = .fixed(Date().addingTimeInterval(max(1, seconds)))
        } else {
            let parts = (body["time"] as? String ?? "07:00").split(separator: ":").compactMap { Int($0) }
            let hour = parts.first ?? 7
            let minute = parts.count > 1 ? parts[1] : 0
            let map: [String: Locale.Weekday] = ["1": .monday, "2": .tuesday, "3": .wednesday, "4": .thursday,
                                                  "5": .friday, "6": .saturday, "7": .sunday]
            let days = ((body["days"] as? [Any]) ?? []).compactMap { map["\($0)"] }
            let time = Alarm.Schedule.Relative.Time(hour: hour, minute: minute)
            schedule = .relative(.init(time: time, repeats: days.isEmpty ? .never : .weekly(days)))
        }

        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(String.LocalizationValue(label)),
                                            stopButton: stop)
        let attributes = AlarmAttributes<Meta>(presentation: AlarmPresentation(alert: alert),
                                               tintColor: Color(red: 0.18, green: 0.43, blue: 0.33))
        let id = UUID()
        _ = try await manager.schedule(id: id, configuration: .alarm(schedule: schedule, attributes: attributes))
        remember(id, for: jarvisID)
        return ["ok": true]
    }
    #endif
}
