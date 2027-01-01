import SwiftUI
import WebKit
import UserNotifications
import WidgetKit

/// Mostra l'interfaccia HTML di Jarvis (cartella web/) e le dà accesso alle funzioni native.
struct WebContainer: UIViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.userContentController.addScriptMessageHandler(
            context.coordinator, contentWorld: .page, name: "jarvis")
        config.userContentController.addUserScript(WKUserScript(
            source: "window.__jarvisNative = true;",
            injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .systemBackground
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = false
        // niente zoom: né con il doppio tocco né con due dita
        view.scrollView.minimumZoomScale = 1
        view.scrollView.maximumZoomScale = 1
        view.scrollView.bouncesZoom = false
        context.coordinator.webView = view
        Bridge.current = context.coordinator
        JarvisDictation.shared.send = { [weak view] kind, text in
            let payload: [String: String] = ["kind": kind, "text": text]
            guard let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            view?.evaluateJavaScript("window.__jarvisDict && window.__jarvisDict(\(json))")
        }

        UNUserNotificationCenter.current().delegate = context.coordinator

        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Il "ponte": la pagina chiama window.webkit.messageHandlers.jarvis.postMessage({...})
/// e riceve una risposta come Promise.
final class Bridge: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate, UNUserNotificationCenterDelegate {
    weak var webView: WKWebView?
    static weak var current: Bridge?
    private var pendingURLs: [URL] = []
    private var loaded = false

    /// Link jarvis://… (per esempio la risposta di Claude dal comando rapido): li passa alla pagina.
    func deliver(_ url: URL) {
        if url.isFileURL { deliverFile(url); return }
        guard loaded, let webView else { pendingURLs.append(url); return }
        guard let data = try? JSONSerialization.data(withJSONObject: [url.absoluteString]),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__jarvisURL && window.__jarvisURL(\(json)[0])")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        webView.scrollView.setZoomScale(1, animated: false)
        let urls = pendingURLs; pendingURLs = []
        urls.forEach(deliver)
        if let f = pendingFile, webView.url?.lastPathComponent == "index.html" {
            pendingFile = nil
            sendFile(text: f.0, name: f.1)
        }
    }

    private var pendingFile: (String, String)?

    /// Un file (pacchetto o backup) aperto con Jarvis da File o dalla condivisione.
    private func deliverFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let name = url.lastPathComponent
        if loaded, let webView, webView.url?.lastPathComponent == "index.html" {
            sendFile(text: text, name: name)
        } else {
            pendingFile = (text, name)
            if loaded, let webView,
               let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
                webView.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
            }
        }
    }

    private func sendFile(text: String, name: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: [text, name]),
              let json = String(data: data, encoding: .utf8) else { return }
        webView?.evaluateJavaScript("(function(a){ window.__jarvisFile && window.__jarvisFile(a[0], a[1]) })(\(json))")
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loaded = false
    }

    // MARK: Messaggi dalla pagina

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else {
            replyHandler(nil, "Messaggio non valido")
            return
        }

        switch type {
        case "share":
            let name = (body["name"] as? String) ?? "jarvis.json"
            let text = (body["text"] as? String) ?? ""
            share(name: name, text: text, replyHandler: replyHandler)

        case "speak":
            JarvisSpeaker.shared.speak((body["text"] as? String) ?? "")
            replyHandler(["ok": true], nil)

        case "stopSpeak":
            JarvisSpeaker.shared.stop()
            replyHandler(["ok": true], nil)

        case "dictStart":
            JarvisDictation.shared.start(reply: replyHandler)

        case "dictStop":
            JarvisDictation.shared.stop()
            replyHandler(["ok": true], nil)

        case "unnotify":
            let id = (body["id"] as? String) ?? ""
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
            replyHandler(["ok": true], nil)

        case "alarm":
            JarvisAlarms.handle(body, reply: replyHandler)

        case "notify":
            let title = body["title"] as? String ?? "Jarvis"
            let text = body["body"] as? String ?? ""
            let seconds = max(1, body["seconds"] as? Double ?? 10)
            let center = UNUserNotificationCenter.current()
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                guard granted else {
                    DispatchQueue.main.async { replyHandler(["scheduled": false], nil) }
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = text
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
                let request = UNNotificationRequest(identifier: (body["id"] as? String) ?? UUID().uuidString,
                                                    content: content, trigger: trigger)
                center.add(request) { error in
                    DispatchQueue.main.async {
                        replyHandler(["scheduled": error == nil], error?.localizedDescription)
                    }
                }
            }

        case "fetch":
            JarvisFetch.get(body, reply: replyHandler)

        case "awake":
            UIApplication.shared.isIdleTimerDisabled = (body["on"] as? Bool) ?? false
            replyHandler(["ok": true], nil)

        case "ocr":
            JarvisOCR.read(body, reply: replyHandler)

        case "barcode":
            JarvisBarcode.shared.scan(from: topViewController(), reply: replyHandler)

        case "scrq":
            replyHandler(["items": ScrittiQueue.drain()], nil)

        case "payq":
            replyHandler(["items": PayQueue.drain()], nil)

        case "widget":
            WidgetStore.save(json: (body["data"] as? String) ?? "{}")
            WidgetCenter.shared.reloadAllTimelines()
            replyHandler(["ok": AppGroup.isAvailable], nil)

        case "wdone":
            replyHandler(["ids": WidgetStore.drain()], nil)

        case "health":
            JarvisHealth.handle(body, reply: replyHandler)

        default:
            replyHandler(nil, "Tipo sconosciuto: \(type)")
        }
    }

    /// Salva il testo in un file temporaneo e apre il menu Condividi di iOS.
    private func share(name: String, text: String, replyHandler: @escaping (Any?, String?) -> Void) {
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            replyHandler(nil, "Impossibile creare il file")
            return
        }
        DispatchQueue.main.async {
            guard let presenter = self.topViewController() else {
                replyHandler(nil, "Nessuna finestra")
                return
            }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.completionWithItemsHandler = { _, completed, _, _ in
                replyHandler(["shared": completed], nil)
            }
            if let pop = sheet.popoverPresentationController, let view = self.webView {
                pop.sourceView = view
                pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
            }
            presenter.present(sheet, animated: true)
        }
    }

    private func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    // MARK: Link esterni (Comandi Rapidi, telefono, mail, siti)

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
            decisionHandler(.allow); return
        }
        if scheme == "file" || scheme == "about" || scheme == "data" || scheme == "blob" {
            decisionHandler(.allow); return
        }
        if (scheme == "http" || scheme == "https") && navigationAction.navigationType != .linkActivated
            && navigationAction.targetFrame != nil {
            decisionHandler(.allow); return   // font e risorse caricate dalla pagina
        }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    /// Link con target="_blank" o window.open: li apre fuori dall'app.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { UIApplication.shared.open(url) }
        return nil
    }

    // MARK: Notifiche anche con l'app aperta

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
