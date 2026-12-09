import CritiqueKit
import SwiftUI

/// Sign-in window (issue #29). Styled like the web login page: dark background, teal button.
struct SignInView: View {
    static let windowID = "sign-in"

    /// A menu-bar app is never in front on its own, so bring it forward with the window.
    static func open(_ openWindow: OpenWindowAction) {
        openWindow(id: windowID)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    @Environment(\.dismissWindow) private var dismissWindow
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Circle().fill(Color.critiqueTeal).frame(width: 10, height: 10).shadow(color: .critiqueTeal, radius: 4)
                Text("Critique").font(.title2.bold())
            }
            Text("Sign in with your Critique account.").foregroundStyle(.secondary)

            TextField("Email", text: $email)
                .textContentType(.username)
                .accessibilityLabel("Email")
            SecureField("Password", text: $password)
                .textContentType(.password)
                .accessibilityLabel("Password")
                .onSubmit(signIn)

            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
            }

            Button(action: signIn) {
                HStack {
                    if busy { ProgressView().controlSize(.small) }
                    Text("Sign in").frame(maxWidth: .infinity)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.critiqueTeal)
            .keyboardShortcut(.defaultAction)
            .disabled(!canSubmit)

            if let signUp = Self.signUpURL {
                Link("Create an account", destination: signUp)
                    .frame(maxWidth: .infinity)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 320)
        .background(Color.critiqueBackground)
        .preferredColorScheme(.dark)
    }

    private func signIn() {
        guard canSubmit else { return }
        busy = true
        error = nil
        Task {
            do {
                try await Critique.shared.signIn(email: email, password: password)
                password = ""
                dismissWindow(id: Self.windowID)
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    /// WEB_URL from mac/Config.xcconfig, so it can point to localhost or the deployed app.
    private static let signUpURL: URL? = {
        guard let web = Bundle.main.object(forInfoDictionaryKey: "WEB_URL") as? String,
              let url = URL(string: web), url.host != nil else { return nil }
        return url.appending(path: "auth/sign-up")
    }()
}

extension Color {
    // The web app's teal (hsl 172 80% 45%) and dark background (hsl 222 22% 6%).
    static let critiqueTeal = Color(red: 0.09, green: 0.81, blue: 0.71)
    static let critiqueBackground = Color(red: 0.05, green: 0.06, blue: 0.07)
}
