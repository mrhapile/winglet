import AppKit
import SwiftUI

@main
struct WingletApp: App {
    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Winglet", systemImage: "paperplane") {
            Button("Quit Winglet") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
