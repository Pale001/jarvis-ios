import SwiftUI
import WebKit
import WidgetKit
import UserNotifications

/// Mostra l'interfaccia HTML di Jarvis (cartella web/) e le dà accesso alle funzioni native.
struct WebContainer: UIViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.addScriptMessageHandler(
            context.coordinator, contentWorld: .page, name: "jarvis")

        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .systemBackground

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
final class Bridge: NSObject, WKScriptMessageHandlerWithReply, UNUserNotificationCenterDelegate {

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else {
            replyHandler(nil, "Messaggio non valido")
            return
        }

        switch type {
        case "diagnostics":
            replyHandler([
                "appGroup": AppGroup.id,
                "appGroupOK": AppGroup.isAvailable,
                "profileGroups": AppGroup.provisionedGroups.isEmpty ? "nessuno" : AppGroup.provisionedGroups.joined(separator: ", "),
                "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
            ], nil)

        case "widget":
            let text = body["text"] as? String ?? ""
            SharedStore.save(WidgetMessage(text: text, date: Date()))
            WidgetCenter.shared.reloadAllTimelines()
            replyHandler(["saved": AppGroup.isAvailable], nil)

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
                let request = UNNotificationRequest(identifier: UUID().uuidString,
                                                    content: content, trigger: trigger)
                center.add(request) { error in
                    DispatchQueue.main.async {
                        replyHandler(["scheduled": error == nil], error?.localizedDescription)
                    }
                }
            }

        default:
            replyHandler(nil, "Tipo sconosciuto: \(type)")
        }
    }

    /// Mostra la notifica anche con l'app aperta.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
