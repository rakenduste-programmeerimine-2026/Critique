import CritiqueKit
import SwiftUI

// Menu-bar app (LSUIElement = YES, so no Dock icon). It also holds the widget extension.
@main
struct CritiqueApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent().environment(model)
        } label: {
            // The label is always on screen, so it opens the sign-in window when the session goes.
            MenuLabel().environment(model)
        }

        // Window, not WindowGroup, so only one sign-in window can open.
        Window("Sign in to Critique", id: SignInView.windowID) {
            SignInView()
        }
        .windowResizability(.contentSize)
    }
}

@MainActor @Observable
final class AppModel {
    var signedIn: Bool?
    var summary: Summary?

    func watch() async {
        for await signedIn in Critique.shared.signedInChanges {
            self.signedIn = signedIn
            summary = nil
            if signedIn { await refresh() }
        }
    }

    func refresh() async {
        summary = try? await Critique.shared.summary()
    }
}

private struct MenuLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: "checklist")
            .task { await model.watch() }
            .onChange(of: model.signedIn) { _, signedIn in
                if signedIn == false { SignInView.open(openWindow) }
            }
    }
}

private struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.signedIn == true {
            if let s = model.summary {
                Text("Level \(s.level) · \(s.xp) XP")
                Text("\(s.tasks.count) open tasks · \(s.habits.filter(\.doneToday).count)/\(s.habits.count) habits today")
            }
            Button("Refresh") { Task { await model.refresh() } }
                .keyboardShortcut("r")
            Divider()
            Button("Sign out") { Task { try? await Critique.shared.signOut() } }
        } else {
            Button("Sign in…") { SignInView.open(openWindow) }
        }
        Divider()
        Button("Quit Critique") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
