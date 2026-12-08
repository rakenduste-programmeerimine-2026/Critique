import Foundation
import Supabase

/// The one API for all Critique data. The UI never calls Supabase directly.
/// The database sets `position` and `done_at` (trigger tasks_rules), so this code never sets them.
public struct Critique: Sendable {
    public static let shared = Critique(client: makeClient())

    let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    /// Everything the menu-bar app and the widget show, for "today" in the time zone of this Mac.
    public func summary() async throws -> Summary {
        try await run {
            try await client.rpc("today_summary", params: ["p_tz": TimeZone.current.identifier])
                .execute().value
        }
    }

    public func completeTask(id: UUID) async throws {
        try await run {
            try await client.from("tasks").update(["status": "done"]).eq("id", value: id).execute()
        }
    }

    public func addTask(title: String) async throws {
        let title = try Self.checkedTitle(title)
        try await run {
            try await client.from("tasks").insert(["title": title, "status": "todo"]).execute()
        }
    }

    /// Checks in the habit on `day`, or removes the check-in. Returns true when the day is now done.
    @discardableResult
    public func toggleCheckin(habitId: UUID, day: Date) async throws -> Bool {
        try await run {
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

    private func run<T>(_ call: () async throws -> T) async throws -> T {
        do {
            return try await call()
        } catch {
            throw CritiqueError.from(error)
        }
    }
}

/// The Supabase client from SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in Info.plist (from mac/Config.xcconfig).
private func makeClient() -> SupabaseClient {
    let info = Bundle.main.infoDictionary ?? [:]
    guard let urlString = info["SUPABASE_URL"] as? String, let url = URL(string: urlString), url.host != nil,
          let key = info["SUPABASE_PUBLISHABLE_KEY"] as? String, !key.isEmpty
    else {
        fatalError("Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in mac/Config.xcconfig.")
    }
    return SupabaseClient(supabaseURL: url, supabaseKey: key)
}
