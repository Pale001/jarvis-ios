import SwiftUI

extension Color {
    static func jarvis(_ light: UInt32, _ dark: UInt32, _ scheme: ColorScheme) -> Color {
        let v = scheme == .dark ? dark : light
        return Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// Le quattro azioni rapide: ognuna apre Jarvis nel punto giusto.
enum Azione: String, CaseIterable, Identifiable {
    case task, nota, out, voce
    var id: String { rawValue }
    var nome: String { ["task": "Attività", "nota": "Nota", "out": "Spesa", "voce": "Voce"][rawValue]! }
    var simbolo: String { ["task": "checkmark.circle", "nota": "square.and.pencil", "out": "eurosign.circle", "voce": "mic"][rawValue]! }
    var url: URL { URL(string: "jarvis://nuovo/" + rawValue)! }
}

struct IconaView: View {
    let azione: Azione
    var testo = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: azione.simbolo).font(.system(size: 20, weight: .medium))
            if testo { Text(azione.nome).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .foregroundStyle(azione == .out ? Color.jarvis(0x047857, 0x34D399, scheme) : Color.jarvis(0x2563EB, 0x6E9BFF, scheme))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Un giorno visto dal widget, già filtrato.
struct Giorno {
    var titolo: String
    var tasks: [WidgetData.Attivita]
    var events: [WidgetData.Impegno]
    var fatte: Set<String>
    var oggi: String
    var avviso = ""      // se il widget non può leggere le attività
}

struct OggiView<Spunta: View>: View {
    let giorno: Giorno
    let grande: Bool
    @ViewBuilder let spunta: (WidgetData.Attivita, Bool) -> Spunta
    @Environment(\.colorScheme) private var scheme

    private var maxTasks: Int { grande ? (giorno.events.isEmpty ? 8 : 9 - min(3, giorno.events.count) - 1) : 3 }

    var body: some View {
        if grande {
            VStack(alignment: .leading, spacing: 10) {
                elenco
                HStack(spacing: 8) { ForEach(Azione.allCases) { a in Link(destination: a.url) { IconaView(azione: a) } } }
                    .frame(height: 54)
            }
        } else {
            HStack(spacing: 12) {
                elenco
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { tasto(.task); tasto(.nota) }
                    GridRow { tasto(.out); tasto(.voce) }
                }
                .frame(width: 104)
            }
        }
    }

    private func tasto(_ a: Azione) -> some View { Link(destination: a.url) { IconaView(azione: a) } }

    private var elenco: some View {
        VStack(alignment: .leading, spacing: 7) {
            Link(destination: URL(string: "jarvis://oggi")!) {
                HStack(spacing: 5) {
                    Text(giorno.titolo).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if altre > 0 { Text("+\(altre)").font(.system(size: 12)).foregroundStyle(.secondary) }
                }
            }
            if !giorno.avviso.isEmpty {
                Text(giorno.avviso).font(.system(size: 13)).foregroundStyle(.secondary)
            } else if giorno.tasks.isEmpty && (!grande || giorno.events.isEmpty) {
                if let e = giorno.events.first { riga(e) }
                Text("Nessuna attività per oggi.").font(.system(size: 13)).foregroundStyle(.secondary)
            } else {
                if grande { ForEach(giorno.events.prefix(3)) { riga($0) } }
                ForEach(giorno.tasks.prefix(maxTasks)) { riga($0) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var altre: Int { max(0, giorno.tasks.count - maxTasks) }

    private func riga(_ e: WidgetData.Impegno) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(Color.jarvis(0x2563EB, 0x6E9BFF, scheme)).frame(width: 3, height: 16).frame(width: 20)
            Text(e.t).font(.system(size: 14)).lineLimit(1)
            Spacer(minLength: 0)
            if !e.s.isEmpty { Text(e.s).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary) }
        }
    }

    private func riga(_ k: WidgetData.Attivita) -> some View {
        let fatta = giorno.fatte.contains(k.id), tardi = k.d < giorno.oggi
        return HStack(spacing: 8) {
            spunta(k, fatta)
            Text(k.t).font(.system(size: 14)).lineLimit(1).strikethrough(fatta).foregroundStyle(fatta ? .secondary : .primary)
            Spacer(minLength: 0)
            if tardi && !fatta {
                Group { if grande { Text("in ritardo") } else { Image(systemName: "exclamationmark.circle").accessibilityLabel("In ritardo") } }
                    .font(.system(size: grande ? 11 : 13)).foregroundStyle(Color.jarvis(0xB91C1C, 0xF87171, scheme)).fixedSize()
            } else if !k.h.isEmpty {
                Text(k.h).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
            }
        }
    }
}

/// Il cerchio da toccare: il colore è quello della priorità, come nell'app.
struct Cerchio: View {
    let priorita: Int
    let fatta: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(systemName: fatta ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 19))
            .foregroundStyle(priorita == 1 ? Color.jarvis(0xDC2626, 0xF87171, scheme) : priorita == 2 ? Color.jarvis(0xD97706, 0xFBBF24, scheme)
                : priorita == 3 ? Color.jarvis(0x2563EB, 0x6E9BFF, scheme) : Color.secondary)
            .frame(width: 20, height: 22)
            .contentShape(Rectangle())
    }
}
