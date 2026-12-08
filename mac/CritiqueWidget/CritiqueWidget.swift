import SwiftUI
import WidgetKit

// Empty widget. Issue #31 adds the real timeline, sizes and App Intents.
struct Entry: TimelineEntry {
    let date: Date
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

struct CritiqueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CritiqueWidget", provider: Provider()) { _ in
            Text("Critique")
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Critique")
        .description("Your tasks and habits for today.")
    }
}

@main
struct CritiqueWidgetBundle: WidgetBundle {
    var body: some Widget { CritiqueWidget() }
}
