import WidgetKit
import SwiftUI

struct JarvisEntry: TimelineEntry {
    let date: Date
    let message: WidgetMessage?
    let groupOK: Bool
}

struct JarvisProvider: TimelineProvider {
    func placeholder(in context: Context) -> JarvisEntry {
        JarvisEntry(date: Date(), message: WidgetMessage(text: "Ciao Filippo", date: Date()), groupOK: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (JarvisEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JarvisEntry>) -> Void) {
        // L'app chiede il ridisegno quando invii un testo, quindi qui non serve un orario.
        completion(Timeline(entries: [current()], policy: .never))
    }

    private func current() -> JarvisEntry {
        JarvisEntry(date: Date(), message: SharedStore.load(), groupOK: AppGroup.isAvailable)
    }
}

struct JarvisWidgetView: View {
    let entry: JarvisEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("JARVIS")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)

            if !entry.groupOK {
                Text("Condivisione con l'app non disponibile")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if let message = entry.message {
                Text(message.text)
                    .font(.headline)
                    .lineLimit(3)
                Spacer(minLength: 0)
                Text(message.date, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("Nessun messaggio. Apri Jarvis e invia un testo.")
                    .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct JarvisWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JarvisWidget", provider: JarvisProvider()) { entry in
            JarvisWidgetView(entry: entry)
        }
        .configurationDisplayName("Jarvis")
        .description("Prova di collegamento tra app e widget.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
