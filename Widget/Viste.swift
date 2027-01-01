import SwiftUI

extension Color {
    static func jarvis(_ light: UInt32, _ dark: UInt32, _ scheme: ColorScheme) -> Color {
        let v = scheme == .dark ? dark : light
        return Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// Le azioni rapide: ognuna apre Jarvis nel punto giusto.
enum Azione: String, CaseIterable, Identifiable {
    case task, nota, out, voce, ev, focus
    var id: String { rawValue }
    var nome: String { ["task": "Attività", "nota": "Nota", "out": "Spesa", "voce": "Voce", "ev": "Evento", "focus": "Focus"][rawValue]! }
    var simbolo: String { ["task": "checkmark.circle", "nota": "square.and.pencil", "out": "eurosign.circle", "voce": "mic", "ev": "calendar.badge.plus", "focus": "timer"][rawValue]! }
    var url: URL { URL(string: "jarvis://nuovo/" + rawValue)! }
    var urlLavoro: URL { URL(string: "jarvis://nuovo/" + rawValue + "?m=l")! }
}

/// Un giorno visto dal widget.
struct Giorno {
    var oggi: String                       // "2027-01-01"
    var ora: String                        // "09:30"
    var tasks: [WidgetData.Attivita] = []
    var events: [WidgetData.Impegno] = []  // da oggi in poi, in ordine
    var fatte: Set<String> = []
    var avviso = ""                        // se il widget non può leggere i dati
}

enum Testo {
    static func data(_ d: String) -> Date? {
        let p = d.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? Calendar(identifier: .gregorian).date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
    }
    static func formato(_ f: String, _ date: Date) -> String {
        let x = DateFormatter()
        x.locale = Locale(identifier: "it_IT")
        x.calendar = Calendar(identifier: .gregorian)
        x.dateFormat = f
        return x.string(from: date)
    }
    /// «domani» oppure «mercoledì 6 gen»
    static func quando(_ d: String, oggi: String) -> String {
        guard let a = data(d), let b = data(oggi) else { return d }
        let n = Calendar(identifier: .gregorian).dateComponents([.day], from: b, to: a).day ?? 0
        return n == 1 ? "domani" : formato("EEEE d MMM", a)
    }
}

private func urlGiorno(_ d: String) -> URL { URL(string: "jarvis://giorno/" + d)! }

/// Un impegno: pallino colorato, titolo e ora, come nel Calendario.
struct ImpegnoView: View {
    let e: WidgetData.Impegno
    @Environment(\.colorScheme) private var scheme

    private var colore: Color {
        switch e.m {
        case "l": return .jarvis(0x92580A, 0xFBBF24, scheme)
        case "f": return .jarvis(0x0B6E99, 0x5AC8FA, scheme)
        default: return .jarvis(0x2563EB, 0x6E9BFF, scheme)
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: e.m == "f" ? "star.circle.fill" : "circle.fill").font(.system(size: 13))
            Text(e.t).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if !e.s.isEmpty { Text(e.s).font(.system(size: 11, weight: .medium)).monospacedDigit().fixedSize() }
        }
        .padding(.leading, 4).padding(.trailing, 8)
        .frame(height: 22)
        .foregroundStyle(colore)
        .background(colore.opacity(scheme == .dark ? 0.2 : 0.14), in: Capsule())
    }
}

/// Come il Calendario di Apple: oggi a sinistra, i prossimi giorni con qualcosa a destra.
struct CalendarioView: View {
    let giorno: Giorno
    let altezza: CGFloat
    @Environment(\.colorScheme) private var scheme

    private var diOggi: [WidgetData.Impegno] { giorno.events.filter { $0.d == giorno.oggi && ($0.e.isEmpty || $0.e > giorno.ora) } }

    private struct Gruppo: Identifiable { let id: String; var voci: [WidgetData.Impegno] }

    /// Solo quello che ci sta tutto intero nell'altezza.
    private var prossimi: [Gruppo] {
        var left = altezza + 3, out: [Gruppo] = []
        for e in giorno.events where e.d > giorno.oggi {
            let nuovo = out.last?.id != e.d, costo: CGFloat = (nuovo ? 19 : 0) + 25
            if left < costo { break }
            left -= costo
            if nuovo { out.append(Gruppo(id: e.d, voci: [e])) } else { out[out.count - 1].voci.append(e) }
        }
        return out
    }

    var body: some View {
        let data = Testo.data(giorno.oggi) ?? Date(), posto = max(1, Int((altezza + 3 - 48) / 25)), g = prossimi
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Link(destination: urlGiorno(giorno.oggi)) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Testo.formato("EEEE", data).uppercased()).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.jarvis(0xD70015, 0xFF6961, scheme)).frame(height: 13)
                        Text(Testo.formato("d", data)).font(.system(size: 32)).foregroundStyle(.primary).frame(height: 32)
                    }
                    .frame(maxWidth: .infinity, minHeight: 45, maxHeight: 45, alignment: .topLeading)
                }
                if !giorno.avviso.isEmpty {
                    Text(giorno.avviso).font(.system(size: 12)).foregroundStyle(.secondary)
                } else if diOggi.isEmpty {
                    Text("Nessun impegno").font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    ForEach(diOggi.prefix(posto)) { e in Link(destination: urlGiorno(e.d)) { ImpegnoView(e: e) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                if g.isEmpty && giorno.avviso.isEmpty { Text("Niente nei prossimi giorni").font(.system(size: 12)).foregroundStyle(.secondary) }
                ForEach(g) { x in
                    Text(Testo.quando(x.id, oggi: giorno.oggi).uppercased()).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85).frame(height: 16)
                    ForEach(x.voci) { e in Link(destination: urlGiorno(e.d)) { ImpegnoView(e: e) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: altezza, alignment: .top)
    }
}

/// Il widget grande per la pagina del lavoro: impegni, cose da fare e quattro pulsanti.
struct LavoroView<Spunta: View>: View {
    let giorno: Giorno
    @ViewBuilder let spunta: (WidgetData.Attivita, Bool) -> Spunta
    @Environment(\.colorScheme) private var scheme
    private let posto = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CalendarioView(giorno: giorno, altezza: 120)
            Divider().padding(.vertical, 8)
            HStack {
                Text("Da fare").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                if giorno.tasks.count > posto { Text("altre \(giorno.tasks.count - posto)").font(.system(size: 11.5)).foregroundStyle(.secondary) }
            }
            if giorno.avviso.isEmpty && giorno.tasks.isEmpty {
                Text("Niente da fare per lavoro.").font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 6)
            }
            ForEach(giorno.tasks.prefix(posto)) { riga($0) }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                ForEach([Azione.task, .ev, .nota, .focus]) { a in
                    Link(destination: a.urlLavoro) {
                        VStack(spacing: 2) {
                            Image(systemName: a.simbolo).font(.system(size: 17, weight: .medium)).frame(height: 20)
                            Text(a.nome).font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
            }
        }
    }

    private func riga(_ k: WidgetData.Attivita) -> some View {
        let fatta = giorno.fatte.contains(k.id), tardi = k.d < giorno.oggi
        return HStack(spacing: 8) {
            spunta(k, fatta)
            Text(k.t).font(.system(size: 14)).lineLimit(1).strikethrough(fatta).foregroundStyle(fatta ? .secondary : .primary)
            Spacer(minLength: 0)
            Text(tardi ? "in ritardo" : k.d > giorno.oggi ? Testo.quando(k.d, oggi: giorno.oggi) : k.h)
                .font(.system(size: 11.5)).monospacedDigit().fixedSize()
                .foregroundStyle(tardi && !fatta ? Color.jarvis(0xB91C1C, 0xF87171, scheme) : Color.secondary)
        }
        .frame(height: 29)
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
