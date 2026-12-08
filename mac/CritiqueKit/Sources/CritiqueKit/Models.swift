import Foundation

// The JSON of the RPC today_summary (supabase/migrations/0005_today_summary.sql).
// Decoding ignores keys that a model does not have, so the RPC can add keys later.

public struct Summary: Codable, Equatable, Sendable {
    public let xp: Int
    public let level: Int
    /// 0...1, the part of the current level that is done.
    public let progress: Double
    public let habits: [HabitToday]
    public let tasks: [OpenTask]
}

public struct HabitToday: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let emoji: String?
    public let doneToday: Bool
    public let streak: Int

    enum CodingKeys: String, CodingKey {
        case id, name, emoji, streak
        case doneToday = "done_today"
    }
}

public struct OpenTask: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    /// "todo" or "in_progress".
    public let status: String
    public let position: Int
}
