// The widget configuration initializers, wrapped to note which widget is being drawn (WidgetMargins.c).
// rewrite_app.py renames a widget's imports of the two WidgetKit initializers to these (same signature).
import SwiftUI
import WidgetKit

extension StaticConfiguration {
    @_silgen_name("$encoreStaticConfiguration")
    public init<Provider: TimelineProvider>(encoreKind kind: String, provider: Provider,
            @ViewBuilder content: @escaping (Provider.Entry) -> Content) {
        self.init(kind: kind, provider: provider, content: encoreTrackedWidget(kind, content))
    }
}

extension IntentConfiguration {
    @_silgen_name("$encoreIntentConfiguration")
    public init<Provider: IntentTimelineProvider>(encoreKind kind: String, intent: Intent.Type, provider: Provider,
            @ViewBuilder content: @escaping (Provider.Entry) -> Content) where Provider.Intent == Intent {
        self.init(kind: kind, intent: intent, provider: provider, content: encoreTrackedWidget(kind, content))
    }
}
