import SwiftUI
import WidgetKit
import AppIntents

private struct Selection: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Selection" }
}

private struct Entry: TimelineEntry {
    let date = Date()
}

private struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry() }
    func snapshot(for configuration: Selection, in context: Context) async -> Entry { Entry() }
    func timeline(for configuration: Selection, in context: Context) async -> Timeline<Entry> {
        Timeline(entries: [Entry()], policy: .never)
    }
}

@main struct WidgetClient {
    @MainActor static func main() {
        inspectIntent(Selection.self)
        var labels = 0
        func makeLabel() -> Text {
            labels += 1
            return Text("Widget")
        }
        for _ in 0..<32 {
            let button = Button(intent: Selection()) { makeLabel() }
            withExtendedLifetime(button) {}
            let widget = AppIntentConfiguration(kind: "org.encore.test", intent: Selection.self,
                                                provider: Provider()) { _ in EmptyView() }
            inspect(widget)
        }
        precondition(labels == 32)
        print("AppIntentConfiguration constructed 32 widget bodies")
    }

    @inline(never) static func inspectIntent<I: AppIntent>(_ type: I.Type) {
        precondition(I.PerformResult.self == Never.self)
        precondition(I.PerformResult.Value.self == Never.self)
    }

    @MainActor @inline(never) static func inspect<C: WidgetConfiguration>(_ widget: C) {
        withExtendedLifetime(widget.body) { precondition(MemoryLayout<C.Body>.size > 0) }
    }
}
