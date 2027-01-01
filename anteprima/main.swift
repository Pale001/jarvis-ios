import SwiftUI
import AppKit
typealias A = WidgetData.Attivita
typealias I = WidgetData.Impegno
// ImageRenderer non disegna i Link veri
struct Link<L: View>: View { let l: L; init(destination: URL, @ViewBuilder label: () -> L) { l = label() }; var body: some View { l } }
let t = "2027-01-01"
let ts = [A(id: "1", t: "Revisione armatura Mark 50", d: t, h: "09:00", p: 1, m: "l"), A(id: "2", t: "Preparare la presentazione per lo Stark Expo", d: "2027-01-02", h: "", p: 2, m: "l"),
          A(id: "3", t: "Rinnovare contratto", d: "2026-12-29", h: "", p: 3, m: "l"), A(id: "5", t: "Leggere il rapporto", d: t, h: "", p: 4, m: "l"), A(id: "6", t: "Altro", d: t, h: "", p: 4, m: "l")]
let es = [I(id: "f", t: "Capodanno", d: t, s: "", e: "", m: "f"), I(id: "a", t: "Focus Progetto", d: t, s: "09:00", e: "10:00", m: "l"), I(id: "b", t: "Pranzo con Rhodey", d: t, s: "13:00", e: "14:00", m: "p"),
          I(id: "c", t: "Consiglio Stark", d: "2027-01-02", s: "10:00", e: "11:00", m: "l"), I(id: "d", t: "Epifania", d: "2027-01-06", s: "", e: "", m: "f"), I(id: "e", t: "Dentista", d: "2027-01-08", s: "", e: "", m: "p")]
let g = Giorno(oggi: t, ora: "08:00", tasks: ts, events: es, fatte: ["5"])
let v = Giorno(oggi: t, ora: "08:00")
let n = Giorno(oggi: t, ora: "08:00", avviso: "Apri Jarvis una volta per vedere gli impegni.")
@MainActor func base<V: View>(_ x: V, _ h: CGFloat, _ dark: Bool) -> some View {
    x.frame(width: 338, height: h).background(dark ? Color(white: 0.11) : .white).clipShape(RoundedRectangle(cornerRadius: 22)).environment(\.colorScheme, dark ? .dark : .light)
}
@MainActor func med(_ g: Giorno, _ dark: Bool) -> some View { base(CalendarioView(giorno: g, altezza: 132).padding(.horizontal, 16), 158, dark) }
@MainActor func big(_ g: Giorno, _ dark: Bool) -> some View {
    base(LavoroView(giorno: g) { k, f in Cerchio(priorita: k.p, fatta: f) }.padding(16), 354, dark)
}
MainActor.assumeIsolated {
    var w = g; w.events = es.filter { $0.m != "p" }
    let all = HStack(alignment: .top, spacing: 14) {
        VStack(spacing: 14) { med(g, true); med(g, false); med(n, true) }
        VStack(spacing: 14) { big(w, true); med(v, true) }
        big(w, false)
    }.padding(14).background(Color.gray)
    let r = ImageRenderer(content: all); r.scale = 1
    let b = NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!.base64EncodedString()
    var i = b.startIndex
    while i < b.endIndex { let j = b.index(i, offsetBy: 2000, limitedBy: b.endIndex) ?? b.endIndex; print("PNG:" + b[i..<j]); i = j }
}
