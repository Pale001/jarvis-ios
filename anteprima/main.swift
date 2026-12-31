import SwiftUI
import AppKit
typealias A = WidgetData.Attivita
typealias I = WidgetData.Impegno
// ImageRenderer non disegna i Link veri
struct Link<L: View>: View { let l: L; init(destination: URL, @ViewBuilder label: () -> L) { l = label() }; var body: some View { l } }
let t = "2026-12-31"
let ts = [A(id: "1", t: "Chiamare Pepper per la cena", d: t, h: "10:00", p: 1), A(id: "2", t: "Preparare la presentazione per lo Stark Expo", d: t, h: "", p: 2),
          A(id: "3", t: "Rinnovare assicurazione", d: "2026-12-29", h: "", p: 3), A(id: "5", t: "Leggere 20 pagine", d: t, h: "", p: 4), A(id: "6", t: "Lista bagaglio", d: t, h: "18:30", p: 4)]
let es = [I(id: "a", t: "Pranzo con Rhodey", d: t, s: "13:00", e: "14:00"), I(id: "b", t: "Allenamento con Happy", d: t, s: "18:30", e: "19:45")]
@MainActor func shot(_ g: Giorno, _ big: Bool, _ dark: Bool) -> some View {
    OggiView(giorno: g, grande: big) { k, f in Cerchio(priorita: k.p, fatta: f) }
        .padding(16).frame(width: 338, height: big ? 354 : 158)
        .background(dark ? Color(white: 0.11) : .white, in: RoundedRectangle(cornerRadius: 22))
        .environment(\.colorScheme, dark ? .dark : .light)
}
MainActor.assumeIsolated {
    let g = Giorno(titolo: "Giovedì 31 dicembre", tasks: ts, events: es, fatte: ["2"], oggi: t)
    let v = Giorno(titolo: "Giovedì 31 dicembre", tasks: [], events: [], fatte: [], oggi: t)
    let n = Giorno(titolo: "Giovedì 31 dicembre", tasks: [], events: [], fatte: [], oggi: t, avviso: "Apri Jarvis una volta per vedere qui le attività.")
    let all = HStack(alignment: .top, spacing: 14) {
        VStack(spacing: 14) { shot(g, false, false); shot(v, false, false); shot(n, false, true) }
        VStack(spacing: 14) { shot(g, true, false); shot(g, false, true) }
        shot(g, true, true)
    }.padding(14).background(Color.gray)
    let r = ImageRenderer(content: all); r.scale = 1
    let rep = NSBitmapImageRep(cgImage: r.cgImage!)
    let b = rep.representation(using: .png, properties: [:])!.base64EncodedString()
    var i = b.startIndex
    while i < b.endIndex { let j = b.index(i, offsetBy: 2000, limitedBy: b.endIndex) ?? b.endIndex; print("PNG:" + b[i..<j]); i = j }
}
