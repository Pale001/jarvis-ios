import AppIntents
import Foundation

// MARK: Scrivere in Jarvis dalla Home senza aprirlo (icone fatte con Comandi Rapidi)
// Le azioni mettono il testo in coda; la pagina lo prende quando Jarvis si apre.

enum ScrittiQueue {
    private static let key = "scrq"
    private static let lock = NSLock()

    static func add(kind: String, text: String, work: Bool = false) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        var items = UserDefaults.standard.array(forKey: key) as? [[String: Any]] ?? []
        items.append(["kind": kind, "text": clean, "m": work ? "l" : "p",
                      "at": (Date().timeIntervalSince1970 * 1000).rounded()])
        UserDefaults.standard.set(items, forKey: key)
    }

    static func drain() -> [[String: Any]] {
        lock.lock(); defer { lock.unlock() }
        let items = UserDefaults.standard.array(forKey: key) as? [[String: Any]] ?? []
        UserDefaults.standard.removeObject(forKey: key)
        return items
    }
}

struct AggiungiAttivita: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi attività"
    static let description = IntentDescription("Scrivi un'attività senza aprire Jarvis. Capisce anche giorno e ora.")
    static let openAppWhenRun = false

    @Parameter(title: "Attività", requestValueDialog: "Cosa devi fare?") var testo: String
    @Parameter(title: "Lavoro", default: false) var lavoro: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Aggiungi attività \(\.$testo)") { \.$lavoro }
    }

    func perform() async throws -> some IntentResult {
        ScrittiQueue.add(kind: "attivita", text: testo, work: lavoro)
        return .result()
    }
}

struct AggiungiNota: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi nota"
    static let description = IntentDescription("Scrivi una nota senza aprire Jarvis.")
    static let openAppWhenRun = false

    @Parameter(title: "Nota", requestValueDialog: "Cosa vuoi annotare?") var testo: String
    @Parameter(title: "Lavoro", default: false) var lavoro: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Aggiungi nota \(\.$testo)") { \.$lavoro }
    }

    func perform() async throws -> some IntentResult {
        ScrittiQueue.add(kind: "nota", text: testo, work: lavoro)
        return .result()
    }
}

struct AggiungiSpesa: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi spesa"
    static let description = IntentDescription("Scrivi una spesa senza aprire Jarvis, per esempio «8,30 tabacco».")
    static let openAppWhenRun = false

    @Parameter(title: "Spesa", requestValueDialog: "Quanto e dove? Per esempio: 8,30 tabacco") var testo: String

    static var parameterSummary: some ParameterSummary {
        Summary("Aggiungi spesa \(\.$testo)")
    }

    func perform() async throws -> some IntentResult {
        ScrittiQueue.add(kind: "spesa", text: testo)
        return .result()
    }
}
