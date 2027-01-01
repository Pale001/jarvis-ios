import Foundation

/// Quello che l'app passa al widget: attività e impegni dei prossimi giorni.
struct WidgetData: Codable {
    struct Attivita: Codable, Identifiable {
        var id: String
        var t: String      // titolo
        var d: String      // giorno, "2026-12-31"
        var h: String      // ora, "09:00" oppure vuota
        var p: Int         // priorità, da 1 a 4
        var m: String?     // "p" personale, "l" lavoro
    }
    struct Impegno: Codable, Identifiable {
        var id: String
        var t: String
        var d: String
        var s: String      // inizio, vuoto se dura tutto il giorno
        var e: String      // fine
        var m: String?     // "p" personale, "l" lavoro, "f" festa
    }
    var tasks: [Attivita] = []
    var events: [Impegno] = []
}

/// Spazio comune tra app e widget. Senza App Group il widget non vede i dati, ma le icone funzionano lo stesso.
enum WidgetStore {
    private static let dataKey = "wdata", doneKey = "wdone"

    static func save(json: String) { AppGroup.defaults?.set(json, forKey: dataKey) }

    static func load() -> WidgetData? {
        guard AppGroup.isAvailable, let s = AppGroup.defaults?.string(forKey: dataKey) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: Data(s.utf8))
    }

    /// Attività spuntate nel widget che l'app non ha ancora registrato.
    static var done: [String] { AppGroup.defaults?.stringArray(forKey: doneKey) ?? [] }

    static func toggle(_ id: String) {
        var ids = done
        if let i = ids.firstIndex(of: id) { ids.remove(at: i) } else { ids.append(id) }
        AppGroup.defaults?.set(ids, forKey: doneKey)
    }

    static func drain() -> [String] {
        let ids = done
        AppGroup.defaults?.removeObject(forKey: doneKey)
        return ids
    }
}
