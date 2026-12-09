import CritiqueKit
import SwiftUI
import WidgetKit

// Desktop widget (issue #31): level, open tasks and today's habits in three sizes.
// A task checkbox runs CompleteTaskIntent and a habit dot runs ToggleCheckinIntent (mac/Shared/Intents.swift).

struct Entry: TimelineEntry {
    let date: Date
    var summary: Summary?
    var signedOut = false
    /// Set when the data is from the cache because the last load failed.
    var cachedAt: Date?
    /// The message of the last failed load, shown when there is no cached data.
    var error: String?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, summary: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        Task { completion(await load()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let entry = await load()
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    private func load() async -> Entry {
        do {
            let summary = try await Critique.shared.summary()
            Cache.save(summary)
            return Entry(date: .now, summary: summary)
        } catch CritiqueError.signedOut {
            return Entry(date: .now, signedOut: true)
        } catch {
            // For example no network: keep the last data and say when it was loaded.
            let cached = Cache.load()
            return Entry(date: .now, summary: cached?.summary, cachedAt: cached?.date, error: error.localizedDescription)
        }
    }
}

/// The last summary, in the App Group, so the widget has data when a load fails.
enum Cache {
    private static let defaults = (Bundle.main.object(forInfoDictionaryKey: "APP_GROUP_ID") as? String)
        .flatMap { UserDefaults(suiteName: $0) }

    static func save(_ summary: Summary) {
        defaults?.set(try? JSONEncoder().encode(summary), forKey: "summary")
        defaults?.set(Date.now, forKey: "summaryDate")
    }

    static func load() -> (summary: Summary, date: Date)? {
        guard let data = defaults?.data(forKey: "summary"),
              let summary = try? JSONDecoder().decode(Summary.self, from: data),
              let date = defaults?.object(forKey: "summaryDate") as? Date else { return nil }
        return (summary, date)
    }
}

// MARK: Views

struct CritiqueWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if entry.signedOut {
                Message(icon: "person.crop.circle", text: "Sign in to Critique")
            } else if let summary = entry.summary {
                VStack(alignment: .leading, spacing: 8) {
                    switch family {
                    case .systemSmall: SmallView(summary: summary)
                    case .systemMedium: MediumView(summary: summary)
                    default: LargeView(summary: summary)
                    }
                    if let cachedAt = entry.cachedAt {
                        Text("Updated \(cachedAt, style: .time)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Message(icon: "exclamationmark.triangle", text: entry.error ?? "No data yet.")
            }
        }
        .foregroundStyle(.white)
        // Fixed dark colours, so the widget reads the same in light and dark mode.
        .containerBackground(Color.critiqueBackground, for: .widget)
    }
}

private struct SmallView: View {
    let summary: Summary

    var body: some View {
        LevelHeader(summary: summary)
        Spacer(minLength: 0)
        Label("\(summary.tasks.count) open tasks", systemImage: "checklist")
        Label("\(summary.doneHabits)/\(summary.habits.count) habits", systemImage: "flame")
    }
}

private struct MediumView: View {
    let summary: Summary

    var body: some View {
        if summary.isEmpty {
            AllDone()
        } else {
            TaskList(tasks: summary.tasks, max: 4)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(summary.habits) { HabitDot(habit: $0) }
                Spacer()
                Text("Lv \(summary.level)").font(.caption.bold()).foregroundStyle(Color.critiqueTeal)
            }
        }
    }
}

private struct LargeView: View {
    let summary: Summary

    var body: some View {
        LevelHeader(summary: summary)
        if summary.isEmpty {
            AllDone()
        } else {
            SectionTitle("Tasks")
            TaskList(tasks: summary.tasks, max: 8)
            Spacer(minLength: 0)
            SectionTitle("Habits today")
            ForEach(summary.habits.prefix(5)) { habit in
                HStack(spacing: 6) {
                    HabitDot(habit: habit)
                    Text([habit.emoji, habit.name].compactMap { $0 }.joined(separator: " ")).lineLimit(1)
                    Spacer()
                    if habit.streak > 0 { Text("🔥 \(habit.streak)").font(.caption).foregroundStyle(.orange) }
                }
                .font(.callout)
            }
        }
    }
}

private struct LevelHeader: View {
    let summary: Summary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Lv \(summary.level)").font(.headline).foregroundStyle(Color.critiqueTeal)
                Spacer()
                Text("\(summary.xp) XP").font(.caption).foregroundStyle(.secondary)
            }
            ProgressView(value: summary.progress).tint(Color.critiqueTeal)
                .accessibilityLabel("Level \(summary.level) progress")
        }
    }
}

private struct TaskList: View {
    let tasks: [OpenTask]
    let max: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(tasks.prefix(max)) { task in
                HStack(spacing: 6) {
                    Button(intent: CompleteTaskIntent(taskId: task.id.uuidString)) {
                        Image(systemName: "circle").foregroundStyle(task.status == "in_progress" ? .orange : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Complete \(task.title)")
                    Text(task.title).lineLimit(1)
                }
                .font(.callout)
            }
            if tasks.count > max {
                Text("+\(tasks.count - max) more").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct HabitDot: View {
    let habit: HabitToday

    var body: some View {
        Button(intent: ToggleCheckinIntent(habitId: habit.id.uuidString)) {
            Circle()
                .fill(habit.doneToday ? Color.critiqueTeal : Color.white.opacity(0.15))
                .frame(width: 12, height: 12)
                .shadow(color: habit.doneToday ? .critiqueTeal : .clear, radius: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(habit.name), \(habit.doneToday ? "done" : "not done") today")
        .accessibilityHint("Toggles today's check-in")
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 4) }
}

private struct AllDone: View {
    var body: some View { Message(icon: "checkmark.seal", text: "All done for today.") }
}

private struct Message: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.critiqueTeal)
            Text(text).font(.callout).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Helpers

extension Summary {
    var doneHabits: Int { habits.filter(\.doneToday).count }
    var isEmpty: Bool { tasks.isEmpty && habits.isEmpty }

    /// Gallery preview data. Summary has no public init, so decode it like the RPC answer.
    static let sample = try! JSONDecoder().decode(Summary.self, from: Data("""
    {"xp": 640, "level": 3, "progress": 0.6,
     "habits": [
       {"id": "00000000-0000-0000-0000-000000000001", "name": "Drink water", "emoji": "💧", "done_today": true, "streak": 5},
       {"id": "00000000-0000-0000-0000-000000000002", "name": "Read 20 pages", "emoji": "📚", "done_today": false, "streak": 2},
       {"id": "00000000-0000-0000-0000-000000000003", "name": "Workout", "emoji": "🏋️", "done_today": true, "streak": 1}],
     "tasks": [
       {"id": "00000000-0000-0000-0000-000000000011", "title": "Write the report", "status": "in_progress", "position": 0},
       {"id": "00000000-0000-0000-0000-000000000012", "title": "Plan next week", "status": "todo", "position": 0},
       {"id": "00000000-0000-0000-0000-000000000013", "title": "Reply to emails", "status": "todo", "position": 1}]}
    """.utf8))
}

extension Color {
    // Same colours as the app: the web app's teal and dark background.
    static let critiqueTeal = Color(red: 0.09, green: 0.81, blue: 0.71)
    static let critiqueBackground = Color(red: 0.05, green: 0.06, blue: 0.07)
}

struct CritiqueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CritiqueWidget", provider: Provider()) { entry in
            CritiqueWidgetView(entry: entry)
        }
        .configurationDisplayName("Critique")
        .description("Your tasks and habits for today.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct CritiqueWidgetBundle: WidgetBundle {
    var body: some Widget { CritiqueWidget() }
}
