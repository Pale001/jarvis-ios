import Foundation

/// Spazio condiviso tra l'app e il widget (App Group).
/// Con un Apple ID gratuito, AltStore può cambiare l'ID del gruppo:
/// in quel caso lo scrive nell'Info.plist sotto "ALTAppGroups", e lo leggiamo da lì.
enum AppGroup {
    static let defaultID = "group.com.filippopiovosi.jarvis"

    static var id: String {
        for bundle in [Bundle.main, parentAppBundle].compactMap({ $0 }) {
            if let groups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
               let first = groups.first {
                return first
            }
        }
        return defaultID
    }

    /// Dentro il widget, Bundle.main è l'estensione: risaliamo all'app che la contiene.
    private static var parentAppBundle: Bundle? {
        let url = Bundle.main.bundleURL
        guard url.pathExtension == "appex" else { return nil }
        return Bundle(url: url.deletingLastPathComponent().deletingLastPathComponent())
    }

    static var defaults: UserDefaults? { UserDefaults(suiteName: id) }

    static var isAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) != nil
    }
}

struct WidgetMessage: Codable {
    var text: String
    var date: Date
}

enum SharedStore {
    private static let key = "widgetMessage"

    static func save(_ message: WidgetMessage) {
        guard let defaults = AppGroup.defaults,
              let data = try? JSONEncoder().encode(message) else { return }
        defaults.set(data, forKey: key)
    }

    static func load() -> WidgetMessage? {
        guard let defaults = AppGroup.defaults,
              let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetMessage.self, from: data)
    }
}
