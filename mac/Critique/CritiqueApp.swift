import SwiftUI

// Menu-bar app (LSUIElement = YES, so no Dock icon). It also holds the widget extension.
@main
struct CritiqueApp: App {
    var body: some Scene {
        MenuBarExtra("Critique", systemImage: "checklist") {
            Text("Critique")
            Divider()
            Button("Quit Critique") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
