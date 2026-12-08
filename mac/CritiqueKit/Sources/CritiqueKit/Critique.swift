import Foundation
import Supabase
import WidgetKit

/// The one API for all Critique data and the sign-in. The UI never calls Supabase directly.
/// The database sets `position` and `done_at` (trigger tasks_rules), so this code never sets them.
/// The session is in the shared Keychain group, so the app and the widget use the same session.
public struct Critique: Sendable {
    public static let shared = Critique(client: makeClient())

    let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    // MARK: Sign-in

    /// True when the Keychain has a session. An expired session still counts: the next call refreshes it.
    public var isSignedIn: Bool {
        client.auth.currentSession != nil
    }

    /// Sends the new signed-in state each time it changes, and the current state first.
    public var signedInChanges: AsyncStream<Bool> {
        AsyncStream { continuation in
            let task = Task {
                continuation.yield(isSignedIn)
                for await (event, session) in client.auth.authStateChanges
                where [.signedIn, .signedOut, .tokenRefreshed].contains(event) {
                    continuation.yield(session != nil)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func signIn(email: String, password: String) async throws {
        try await run {
            _ = try await client.auth.signIn(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password
            )
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Deletes the session from the Keychain, also when the network call to Supabase fails.
    public func signOut() async throws {
        defer { WidgetCenter.shared.reloadAllTimelines() }
        do {
            try await client.auth.signOut(scope: .local)
        } catch where !isSignedIn {
            // The Keychain item is gone. Only the call to Supabase failed, for example with no network.
        } catch {
            throw CritiqueError.from(error)
        }
    }

    // MARK: Data

    /// Everything the menu-bar app and the widget show, for "today" in the time zone of this Mac.
    public func summary() async throws -> Summary {
        try await runSignedIn {
            try await client.rpc("today_summary", params: ["p_tz": TimeZone.current.identifier])
                .execute().value
        }
    }

    public func completeTask(id: UUID) async throws {
        try await runSignedIn {
            try await client.from("tasks").update(["status": "done"]).eq("id", value: id).execute()
        }
    }

    public func addTask(title: String) async throws {
        let title = try Self.checkedTitle(title)
        try await runSignedIn {
            try await client.from("tasks").insert(["title": title, "status": "todo"]).execute()
        }
    }

    /// Checks in the habit on `day`, or removes the check-in. Returns true when the day is now done.
    @discardableResult
    public func toggleCheckin(habitId: UUID, day: Date) async throws -> Bool {
        try await runSignedIn {
            try await client.rpc("toggle_checkin", params: [
                "p_habit_id": habitId.uuidString,
                "p_day": Self.dayString(day),
                "p_tz": TimeZone.current.identifier,
            ]).execute().value
        }
    }

    /// The trimmed title. The same limits as the check on tasks.title (1 to 200 characters).
    /// Postgres char_length counts code points, so count Unicode scalars, not Swift characters.
    static func checkedTitle(_ raw: String) throws -> String {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { throw CritiqueError.invalidTitle("Enter a title.") }
        if title.unicodeScalars.count > 200 {
            throw CritiqueError.invalidTitle("The title can have at most 200 characters.")
        }
        return title
    }

    /// "YYYY-MM-DD" of `day` in `timeZone`.
    static func dayString(_ day: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    /// Runs a data call with a valid session. The requests of supabase-swift send the anon key
    /// when the session refresh fails, so refresh here first, where a failure can show "signed out".
    private func runSignedIn<T>(_ call: () async throws -> T) async throws -> T {
        try await run {
            do {
                _ = try await client.auth.session
            } catch where Self.isRefreshRace(error) && isSignedIn {
                // The other process (app or widget) refreshed first and wrote a new session to the
                // Keychain. Read that session and try one more time.
                _ = try await client.auth.session
            }
            return try await call()
        }
    }

    private func run<T>(_ call: () async throws -> T) async throws -> T {
        do {
            return try await call()
        } catch {
            throw CritiqueError.from(error)
        }
    }

    /// A refresh failed in a way that the other process can cause: its refresh token was already
    /// used or replaced. supabase-swift then throws sessionMissing, but keeps the session in the
    /// Keychain when the other process already wrote a new one. The caller checks for that session.
    static func isRefreshRace(_ error: Error) -> Bool {
        switch error {
        case AuthError.refreshDiscarded, AuthError.sessionMissing:
            return true
        case let error as AuthError:
            return [.refreshTokenAlreadyUsed, .refreshTokenNotFound].contains(error.errorCode)
        default:
            return false
        }
    }
}

/// The Supabase client from Info.plist: SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY (from mac/Config.xcconfig),
/// and KEYCHAIN_ACCESS_GROUP (the Keychain Sharing group of the Xcode project).
private func makeClient() -> SupabaseClient {
    let info = Bundle.main.infoDictionary ?? [:]
    guard let urlString = info["SUPABASE_URL"] as? String, let url = URL(string: urlString), url.host != nil,
          let key = info["SUPABASE_PUBLISHABLE_KEY"] as? String, !key.isEmpty
    else {
        fatalError("Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in mac/Config.xcconfig.")
    }
    guard let accessGroup = info["KEYCHAIN_ACCESS_GROUP"] as? String, !accessGroup.contains("$(") else {
        fatalError("KEYCHAIN_ACCESS_GROUP is missing in Info.plist. Build with a signing team.")
    }
    // No logger: supabase-swift then writes nothing, so the session never goes to the log.
    return SupabaseClient(
        supabaseURL: url, supabaseKey: key,
        options: SupabaseClientOptions(auth: .init(storage: KeychainSessionStorage(accessGroup: accessGroup)))
    )
}
