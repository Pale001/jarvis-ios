import Foundation

/// Spazio condiviso tra l'app e il widget (App Group).
/// Con un Apple ID gratuito, AltStore può cambiare l'ID del gruppo:
/// in quel caso lo scrive nell'Info.plist sotto "ALTAppGroups", e lo leggiamo da lì.
enum AppGroup {
    static let defaultID = "group.com.filippopiovosi.jarvis"

    static var id: String {
        // 1. AltStore scrive l'ID reale nell'Info.plist.
        for bundle in [Bundle.main, parentAppBundle].compactMap({ $0 }) {
            if let groups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
               let first = groups.first {
                return first
            }
        }
        // 2. Sideloadly (e altri) mettono l'ID reale nel profilo di firma.
        if let first = provisionedGroups.first(where: { $0.lowercased().contains("jarvis") }) ?? provisionedGroups.first {
            return first
        }
        return defaultID
    }

    /// Gruppi presenti nel profilo di firma (embedded.mobileprovision) di questo bundle.
    static var provisionedGroups: [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let raw = String(data: data, encoding: .isoLatin1),
              let start = raw.range(of: "<?xml"),
              let end = raw.range(of: "</plist>", range: start.upperBound..<raw.endIndex),
              let plistData = String(raw[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups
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
