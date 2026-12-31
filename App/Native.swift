import AppIntents
import UIKit
import Vision
import VisionKit

// MARK: Pagine web (notizie, podcast, prodotti)

enum JarvisFetch {
    static func get(_ body: [String: Any], reply: @escaping (Any?, String?) -> Void) {
        guard let s = body["url"] as? String, let url = URL(string: s),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            reply(nil, "Indirizzo non valido"); return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
                         forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, error in
            let http = response as? HTTPURLResponse
            var result: String?
            if let data, let http, (200..<300).contains(http.statusCode), data.count < 12_000_000 {
                result = decode(data, charset: http.textEncodingName)
            }
            let message = error?.localizedDescription ?? "Risposta \(http?.statusCode ?? 0)"
            DispatchQueue.main.async {
                if let result { reply(["text": result], nil) } else { reply(nil, message) }
            }
        }.resume()
    }

    /// Usa la codifica dichiarata dal sito o dall'intestazione XML, altrimenti UTF-8.
    private static func decode(_ data: Data, charset: String?) -> String {
        var name = charset
        if name == nil, let head = String(data: data.prefix(300), encoding: .isoLatin1),
           let r = head.range(of: "encoding=[\"'][A-Za-z0-9_-]+", options: .regularExpression) {
            name = String(head[r].dropFirst(10))
        }
        if let name {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId,
               let s = String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))) {
                return s
            }
        }
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: Testo nelle immagini

enum JarvisOCR {
    /// Risponde con i pezzi di testo in pixel: x, y (dall'alto), larghezza, altezza.
    static func read(_ body: [String: Any], reply: @escaping (Any?, String?) -> Void) {
        guard let s = body["data"] as? String, let data = Data(base64Encoded: s),
              let image = UIImage(data: data), let cg = image.cgImage else {
            reply(nil, "Immagine non valida"); return
        }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["it-IT", "en-US"]
            request.usesLanguageCorrection = false
            var items: [[String: Any]] = []
            var problem: String?
            do {
                try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
                for o in request.results ?? [] {
                    guard let t = o.topCandidates(1).first?.string else { continue }
                    let b = o.boundingBox
                    items.append(["t": t, "x": b.minX * w, "y": (1 - b.maxY) * h, "w": b.width * w, "h": b.height * h])
                }
            } catch { problem = error.localizedDescription }
            DispatchQueue.main.async {
                if let problem { reply(nil, problem) } else { reply(["items": items], nil) }
            }
        }
    }
}

private extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: Codici a barre

@MainActor
final class JarvisBarcode: NSObject, DataScannerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    static let shared = JarvisBarcode()
    private var reply: ((Any?, String?) -> Void)?
    private weak var sheet: UIViewController?

    func scan(from presenter: UIViewController?, reply: @escaping (Any?, String?) -> Void) {
        guard self.reply == nil else { reply(["code": ""], nil); return }
        guard let presenter, DataScannerViewController.isSupported, DataScannerViewController.isAvailable else {
            reply(nil, "Fotocamera non disponibile"); return
        }
        self.reply = reply
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced, isHighlightingEnabled: true)
        scanner.delegate = self
        scanner.title = "Inquadra il codice"
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.finish("") })
        let nav = UINavigationController(rootViewController: scanner)
        nav.presentationController?.delegate = self
        sheet = nav
        presenter.present(nav, animated: true) { [weak self] in
            do { try scanner.startScanning() } catch { self?.finish("") }
        }
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        for case .barcode(let code) in addedItems {
            if let value = code.payloadStringValue, !value.isEmpty { finish(value); return }
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish("") }

    private func finish(_ code: String) {
        guard let reply else { return }
        self.reply = nil
        sheet?.dismiss(animated: true)
        reply(["code": code], nil)
    }
}

// MARK: Pagamenti Apple Pay (automazione «Wallet» di Comandi Rapidi)

enum PayQueue {
    private static let key = "payq"
    private static let lock = NSLock()

    static func add(amount: String, merchant: String) {
        lock.lock(); defer { lock.unlock() }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        let now = f.string(from: Date()).split(separator: " ").map(String.init)
        var items = UserDefaults.standard.array(forKey: key) as? [[String: String]] ?? []
        items.append(["date": now[0], "time": now[1], "amount": amount, "merchant": merchant])
        UserDefaults.standard.set(items, forKey: key)
    }

    static func drain() -> [[String: String]] {
        lock.lock(); defer { lock.unlock() }
        let items = UserDefaults.standard.array(forKey: key) as? [[String: String]] ?? []
        UserDefaults.standard.removeObject(forKey: key)
        return items
    }
}

struct RegistraPagamento: AppIntent {
    static let title: LocalizedStringResource = "Registra pagamento"
    static let description = IntentDescription("Segna in Jarvis un pagamento, da confermare in Finanze.")
    static let openAppWhenRun = false

    // facoltativi: se Wallet non passa un valore, il pagamento si salva lo stesso
    @Parameter(title: "Importo") var importo: String?
    @Parameter(title: "Esercente") var esercente: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Registra \(\.$importo) da \(\.$esercente)")
    }

    func perform() async throws -> some IntentResult {
        PayQueue.add(amount: importo ?? "", merchant: esercente ?? "")
        return .result()
    }
}
