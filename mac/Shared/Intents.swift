import AppIntents
import CritiqueKit
import WidgetKit

// The App Intents that the widget buttons and the menu-bar app run. Issue #28.
// This folder is in both the Critique and the CritiqueWidget target: an interactive widget runs
// the intent in the widget extension, and the app runs the same intent from its own buttons.
// The work is one short network call, because the system can stop a slow intent.

/// Marks a task as done. A task that is gone (deleted on the web) changes no row; the reload then hides it.
struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let openAppWhenRun = false
    static let isDiscoverable = false

    @Parameter(title: "Task ID")
    var taskId: String

    init() {}

    init(taskId: String) {
        self.taskId = taskId
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskId) else { throw CritiqueError.server("Task not found.") }
        try await reloadingWidgets { try await Critique.shared.completeTask(id: id) }
        return .result()
    }
}

/// Checks in a habit for today in the time zone of this Mac, or removes today's check-in.
struct ToggleCheckinIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Habit Check-in"
    static let openAppWhenRun = false
    static let isDiscoverable = false

    @Parameter(title: "Habit ID")
    var habitId: String

    init() {}

    init(habitId: String) {
        self.habitId = habitId
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: habitId) else { throw CritiqueError.server("Habit not found.") }
        try await reloadingWidgets { try await Critique.shared.toggleCheckin(habitId: id, day: .now) }
        return .result()
    }
}

/// Runs `call`, then reloads the widgets. On an error the widgets keep their state, except when the user
/// is signed out: then they reload to show the signed-out state. The thrown CritiqueError is a
/// LocalizedError, so the system shows its message.
private func reloadingWidgets(_ call: () async throws -> Void) async throws {
    do {
        try await call()
    } catch CritiqueError.signedOut {
        WidgetCenter.shared.reloadAllTimelines()
        throw CritiqueError.signedOut
    }
    WidgetCenter.shared.reloadAllTimelines()
}
