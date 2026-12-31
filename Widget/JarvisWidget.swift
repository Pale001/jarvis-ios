import AppIntents
import SwiftUI
import WidgetKit

/// Spunta un'attività senza aprire l'app: Jarvis la registra appena lo apri.
struct SpuntaAttivita: AppIntent {
    static let title: LocalizedStringResource = "Spunta attività"
    static let isDiscoverable = false

    @Parameter(title: "Attività") var id: String

    init() {}
    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        WidgetStore.toggle(id)
        return .result()
    }
}

struct OggiEntry: TimelineEntry {
    let date: Date
    let giorno: Giorno
}

struct OggiProvider: TimelineProvider {
    func placeholder(in context: Context) -> OggiEntry { esempio }

    func getSnapshot(in context: Context, completion: @escaping (OggiEntry) -> Void) {
        completion(context.isPreview && WidgetStore.load() == nil ? esempio : entry(Date()))
    }

    /// Una voce adesso, una quando finisce ogni impegno di oggi e una a mezzanotte, così il giorno cambia da solo.
    func getTimeline(in context: Context, completion: @escaping (Timeline<OggiEntry>) -> Void) {
        let now = Date(), cal = Calendar.current
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let today = Self.day(now)
        let ends = (WidgetStore.load()?.events ?? []).filter { $0.d == today && !$0.e.isEmpty }
            .compactMap { Self.time($0.e, on: now) }.filter { $0 > now && $0 < midnight }
        let dates = [now] + Set(ends).sorted() + [midnight]
        completion(Timeline(entries: dates.map(entry), policy: .after(midnight.addingTimeInterval(60))))
    }

    private func entry(_ date: Date) -> OggiEntry {
        let data = WidgetStore.load(), today = Self.day(date), now = Self.format("HH:mm", date)
        return OggiEntry(date: date, giorno: Giorno(
            titolo: Self.format("EEEE d MMMM", date).capitalizzata,
            tasks: (data?.tasks ?? []).filter { $0.d <= today },
            events: (data?.events ?? []).filter { $0.d == today && ($0.e.isEmpty || $0.e > now) },
            fatte: Set(WidgetStore.done), oggi: today,
            avviso: data != nil ? "" : AppGroup.isAvailable ? "Apri Jarvis una volta per vedere qui le attività." : "Qui le attività non si possono leggere. Le icone funzionano."))
    }

    private var esempio: OggiEntry {
        let t = Self.day(Date())
        return OggiEntry(date: Date(), giorno: Giorno(
            titolo: "Oggi",
            tasks: [.init(id: "1", t: "Chiamare Pepper", d: t, h: "10:00", p: 1), .init(id: "2", t: "Preparare la presentazione", d: t, h: "", p: 2),
                    .init(id: "3", t: "Leggere 20 pagine", d: t, h: "", p: 4)],
            events: [.init(id: "4", t: "Pranzo con Rhodey", d: t, s: "13:00", e: "14:00")], fatte: ["3"], oggi: t))
    }

    private static func format(_ f: String, _ date: Date) -> String {
        let x = DateFormatter()
        x.locale = Locale(identifier: "it_IT")
        x.dateFormat = f
        return x.string(from: date)
    }
    static func day(_ date: Date) -> String { format("yyyy-MM-dd", date) }
    private static func time(_ s: String, on date: Date) -> Date? {
        let p = s.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: date) : nil
    }
}

private extension String {
    var capitalizzata: String { prefix(1).uppercased() + dropFirst() }
}

struct OggiWidgetView: View {
    let entry: OggiEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        OggiView(giorno: entry.giorno, grande: family == .systemLarge) { k, fatta in
            Button(intent: SpuntaAttivita(id: k.id)) { Cerchio(priorita: k.p, fatta: fatta) }
                .buttonStyle(.plain)
                .accessibilityLabel((fatta ? "Rimetti da fare: " : "Fatta: ") + k.t)
        }
        .containerBackground(.background, for: .widget)
    }
}

struct OggiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Oggi", provider: OggiProvider()) { OggiWidgetView(entry: $0) }
            .configurationDisplayName("Oggi")
            .description("Le attività di oggi da spuntare e le quattro icone rapide.")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: Le quattro icone, una per una, per la Home e la schermata di blocco

struct IconaEntry: TimelineEntry { let date: Date }

struct IconaProvider: TimelineProvider {
    func placeholder(in context: Context) -> IconaEntry { IconaEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (IconaEntry) -> Void) { completion(IconaEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<IconaEntry>) -> Void) {
        completion(Timeline(entries: [IconaEntry(date: Date())], policy: .never))
    }
}

struct IconaWidgetView: View {
    let azione: Azione
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: azione.simbolo).font(.system(size: 24, weight: .medium))
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: azione.simbolo).font(.system(size: 44, weight: .medium))
                    Text(azione.nome).font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(azione == .out ? Color.green : Color.blue)
            }
        }
        .accessibilityLabel(azione.nome)
        .widgetURL(azione.url)
        .containerBackground(.background, for: .widget)
    }
}

private func icona(_ a: Azione, _ testo: String) -> some WidgetConfiguration {
    StaticConfiguration(kind: "Icona-" + a.rawValue, provider: IconaProvider()) { _ in IconaWidgetView(azione: a) }
        .configurationDisplayName(a.nome)
        .description(LocalizedStringKey(testo))
        .supportedFamilies([.systemSmall, .accessoryCircular])
}

struct IconaAttivita: Widget { var body: some WidgetConfiguration { icona(.task, "Apre Jarvis su una nuova attività.") } }
struct IconaNota: Widget { var body: some WidgetConfiguration { icona(.nota, "Apre Jarvis su una nota nuova.") } }
struct IconaSpesa: Widget { var body: some WidgetConfiguration { icona(.out, "Apre Jarvis su una nuova spesa.") } }
struct IconaVoce: Widget { var body: some WidgetConfiguration { icona(.voce, "Apre Jarvis e ascolta quello che dici.") } }

@main
struct JarvisWidgets: WidgetBundle {
    var body: some Widget {
        OggiWidget()
        IconaAttivita()
        IconaNota()
        IconaSpesa()
        IconaVoce()
    }
}
