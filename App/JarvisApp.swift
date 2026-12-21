import SwiftUI

@main
struct JarvisApp: App {
    var body: some Scene {
        WindowGroup {
            WebContainer()
                .ignoresSafeArea()
                .onOpenURL { url in Bridge.current?.deliver(url) }
        }
    }
}
