import CritiqueKit
import SwiftUI
import WidgetKit

// Menu-bar app (LSUIElement = YES, so no Dock icon). It also holds the widget extension.
// The panel is the desktop to-do list (issue #30): add and tick off tasks, check in habits.
@main
struct CritiqueApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel().environment(model)
        } label: {
            // The label is always on screen, so it opens the sign-in window when the session goes.
            MenuLabel().environment(model)
        }
        .menuBarExtraStyle(.window)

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
    var error: String?
    /// Changes shown at once, before the next summary() confirms them. Summary is read-only.
    var doneTasks: Set<UUID> = []
    var flippedHabits: Set<UUID> = []

    func watch() async {
        for await signedIn in Critique.shared.signedInChanges {
            self.signedIn = signedIn
            summary = nil
            error = nil
            if signedIn { await refresh() }
        }
    }

    // shortcut: a refresh drops every pending local change, so a second change still in flight
    // flickers back until its own refresh; queue the changes if that shows up in use.
    func refresh() async {
        guard signedIn == true else { return }
        do {
            summary = try await Critique.shared.summary()
            doneTasks = []
            flippedHabits = []
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Returns true when the task was added, so the field can be cleared.
    func add(_ title: String) async -> Bool {
        do {
            try await Critique.shared.addTask(title: title)
        } catch {
            self.error = error.localizedDescription
            return false
        }
        WidgetCenter.shared.reloadAllTimelines()
        await refresh()
        return true
    }

    func complete(_ id: UUID) async {
        doneTasks.insert(id)
        await change(undo: { self.doneTasks.remove(id) }) {
            _ = try await CompleteTaskIntent(taskId: id.uuidString).perform()
        }
    }

    func toggle(_ id: UUID) async {
        flippedHabits.formSymmetricDifference([id])
        await change(undo: { self.flippedHabits.formSymmetricDifference([id]) }) {
            _ = try await ToggleCheckinIntent(habitId: id.uuidString).perform()
        }
    }

    /// Runs the same intent as the widget (it reloads the widgets), and puts the old state back on an error.
    private func change(undo: () -> Void, _ call: () async throws -> Void) async {
        do {
            try await call()
        } catch {
            undo()
            self.error = error.localizedDescription
            return
        }
        await refresh()
    }

    func signOut() async {
        do { try await Critique.shared.signOut() } catch { self.error = error.localizedDescription }
    }
}

private struct MenuLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: "checklist")
            .accessibilityLabel("Critique")
            .task { await model.watch() }
            .onChange(of: model.signedIn) { _, signedIn in
                if signedIn == false { SignInView.open(openWindow) }
            }
    }
}

private struct MenuPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var newTitle = ""
    @State private var adding = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.signedIn == true {
                signedInContent
            } else {
                Button("Sign in…") { SignInView.open(openWindow) }
                    .buttonStyle(.borderedProminent)
                    .tint(.critiqueTeal)
                    .frame(maxWidth: .infinity)
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 320)
        .background(Color.critiqueBackground)
        .preferredColorScheme(.dark)
        // The panel view appears each time it opens: load fresh data and focus the field.
        .onAppear {
            fieldFocused = true
            Task { await model.refresh() }
        }
    }

    @ViewBuilder private var signedInContent: some View {
        if let summary = model.summary {
            LevelHeader(summary: summary)
        } else if model.error == nil {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity)
        }

        TextField("Add a task", text: $newTitle)
            .textFieldStyle(.roundedBorder)
            .focused($fieldFocused)
            .disabled(adding)
            .onSubmit(add)
            .accessibilityLabel("Add a task")

        if let error = model.error {
            Text(error).font(.callout).foregroundStyle(.red)
        }

        if let summary = model.summary {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle("Tasks")
                    let tasks = summary.tasks.filter { !model.doneTasks.contains($0.id) }
                    if tasks.isEmpty {
                        Text("Nothing to do. 🎉").foregroundStyle(.secondary)
                    }
                    ForEach(tasks) { TaskRow(task: $0) }

                    if !summary.habits.isEmpty {
                        SectionTitle("Today").padding(.top, 6)
                        ForEach(summary.habits) { HabitRow(habit: $0) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 420)
        }
    }

    @ViewBuilder private var footer: some View {
        if let web = URL.critiqueWeb {
            Link("Open Critique in browser", destination: web)
        }
        HStack {
            if model.signedIn == true {
                Button("Sign out") { Task { await model.signOut() } }
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    private func add() {
        guard !adding, !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        adding = true
        Task {
            if await model.add(newTitle) { newTitle = "" }
            adding = false
            fieldFocused = true
        }
    }
}

private struct LevelHeader: View {
    let summary: Summary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Lv \(summary.level)")
                    .font(.headline)
                    .foregroundStyle(Color.critiqueTeal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.critiqueTeal.opacity(0.15), in: Capsule())
                Spacer()
                Text("\(summary.xp) XP").font(.caption).foregroundStyle(.secondary)
            }
            ProgressView(value: summary.progress)
                .tint(Color.critiqueTeal)
                .accessibilityLabel("Level \(summary.level) progress")
        }
    }
}

private struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: OpenTask

    var body: some View {
        Button { Task { await model.complete(task.id) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "circle")
                    .foregroundStyle(task.status == "in_progress" ? .orange : .secondary)
                Text(task.title)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Complete \(task.title)")
    }
}

private struct HabitRow: View {
    @Environment(AppModel.self) private var model
    let habit: HabitToday

    var body: some View {
        let done = habit.doneToday != model.flippedHabits.contains(habit.id)
        Button { Task { await model.toggle(habit.id) } } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(done ? Color.critiqueTeal : Color.white.opacity(0.15))
                    .frame(width: 12, height: 12)
                    .shadow(color: done ? .critiqueTeal : .clear, radius: 4)
                Text([habit.emoji, habit.name].compactMap { $0 }.joined(separator: " ")).lineLimit(1)
                Spacer(minLength: 0)
                if habit.streak > 0 { Text("🔥 \(habit.streak)").font(.caption).foregroundStyle(.orange) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(habit.name), \(done ? "done" : "not done") today")
        .accessibilityHint("Toggles today's check-in")
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption.bold()).foregroundStyle(.secondary) }
}

extension URL {
    /// WEB_URL from mac/Config.xcconfig, so it can point to localhost or the deployed app.
    static let critiqueWeb: URL? = {
        guard let web = Bundle.main.object(forInfoDictionaryKey: "WEB_URL") as? String,
              let url = URL(string: web), url.host != nil else { return nil }
        return url
    }()
}
