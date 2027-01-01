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

struct JarvisEntry: TimelineEntry {
    let date: Date
    let giorno: Giorno
}

struct JarvisProvider: TimelineProvider {
    let lavoro: Bool

    func placeholder(in context: Context) -> JarvisEntry { esempio }

    func getSnapshot(in context: Context, completion: @escaping (JarvisEntry) -> Void) {
        completion(context.isPreview && WidgetStore.load() == nil ? esempio : entry(Date()))
    }

    /// Una voce adesso, una quando finisce ogni impegno di oggi e una a mezzanotte, così il giorno cambia da solo.
    func getTimeline(in context: Context, completion: @escaping (Timeline<JarvisEntry>) -> Void) {
        let now = Date(), cal = Calendar.current
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let today = Testo.formato("yyyy-MM-dd", now)
        let ends = (WidgetStore.load()?.events ?? []).filter { $0.d == today && !$0.e.isEmpty }
            .compactMap { Self.time($0.e, on: now) }.filter { $0 > now && $0 < midnight }
        let dates = [now] + Set(ends).sorted() + [midnight]
        completion(Timeline(entries: dates.map(entry), policy: .after(midnight.addingTimeInterval(60))))
    }

    private func entry(_ date: Date) -> JarvisEntry {
        let data = WidgetStore.load()
        return JarvisEntry(date: date, giorno: Giorno(
            oggi: Testo.formato("yyyy-MM-dd", date), ora: Testo.formato("HH:mm", date),
            tasks: (data?.tasks ?? []).filter { !lavoro || $0.m == "l" },
            events: (data?.events ?? []).filter { !lavoro || $0.m != "p" },
            fatte: Set(WidgetStore.done),
            avviso: data != nil ? "" : AppGroup.isAvailable ? "Apri Jarvis una volta per vedere gli impegni." : "Il widget non riesce a leggere Jarvis."))
    }

    private var esempio: JarvisEntry {
        let now = Date(), g = Testo.formato("yyyy-MM-dd", now)
        let dom = Testo.formato("yyyy-MM-dd", Calendar.current.date(byAdding: .day, value: 1, to: now)!)
        return JarvisEntry(date: now, giorno: Giorno(
            oggi: g, ora: "08:00",
            tasks: [.init(id: "1", t: "Revisione armatura", d: g, h: "09:00", p: 1, m: "l"), .init(id: "2", t: "Preparare la presentazione", d: dom, h: "", p: 2, m: "l")],
            events: [.init(id: "3", t: "Riunione", d: g, s: "10:00", e: "11:00", m: "l")]
                + (lavoro ? [] : [.init(id: "4", t: "Pranzo con Rhodey", d: g, s: "13:00", e: "14:00", m: "p")])
                + [.init(id: "5", t: "Consiglio Stark", d: dom, s: "10:00", e: "11:00", m: "l")]))
    }

    private static func time(_ s: String, on date: Date) -> Date? {
        let p = s.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: date) : nil
    }
}

struct CalendarioWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Calendario", provider: JarvisProvider(lavoro: false)) { e in
            CalendarioView(giorno: e.giorno, altezza: 132)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Calendario")
        .description("Oggi con i suoi impegni a sinistra, i prossimi giorni a destra.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

struct LavoroWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Lavoro", provider: JarvisProvider(lavoro: true)) { e in
            LavoroView(giorno: e.giorno) { k, fatta in
                Button(intent: SpuntaAttivita(id: k.id)) { Cerchio(priorita: k.p, fatta: fatta) }
                    .buttonStyle(.plain)
                    .accessibilityLabel((fatta ? "Rimetti da fare: " : "Fatta: ") + k.t)
            }
            .padding(16)
            .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Lavoro")
        .description("Solo impegni e attività di lavoro, da spuntare senza aprire Jarvis.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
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
        CalendarioWidget()
        LavoroWidget()
        IconaAttivita()
        IconaNota()
        IconaSpesa()
        IconaVoce()
    }
}
