import WidgetKit
import SwiftUI
import AppIntents

@_silgen_name("encore_widget_configured") private func encoreWidgetConfigured(_ kind: UnsafePointer<CChar>)
@_silgen_name("encore_widget_rendering") private func encoreWidgetRendering(_ kind: UnsafePointer<CChar>)

// Records the configuration being declared, and on each entry which widget is about to be drawn.
func encoreTrackedWidget<Entry, Content>(_ kind: String, _ content: @escaping (Entry) -> Content) -> (Entry) -> Content {
    kind.withCString { encoreWidgetConfigured($0) }
    return { entry in
        kind.withCString { encoreWidgetRendering($0) }
        return content(entry)
    }
}

// iOS 16 cannot present the App Intents widget editor. Expose an ordinary
// timeline with the provider's default intent. Never perform the intent.
public struct WidgetRelevance<Configuration> {}
public struct AppIntentRecommendation<Intent: WidgetConfigurationIntent> {
    public let intent: Intent
    public let description: Text
    public init(intent: Intent, description: Text) {
        self.intent = intent
        self.description = description
    }
}

public protocol AppIntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: WidgetConfigurationIntent
    typealias Context = TimelineProviderContext
    func recommendations() -> [AppIntentRecommendation<Intent>]
    func placeholder(in context: Context) -> Entry
    func snapshot(for configuration: Intent, in context: Context) async -> Entry
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry>
    func relevance() async -> WidgetRelevance<Intent>
}

extension AppIntentTimelineProvider {
    public func recommendations() -> [AppIntentRecommendation<Intent>] { [] }
    public func relevance() async -> WidgetRelevance<Intent> { WidgetRelevance() }
}

private struct DefaultTimeline<Provider: AppIntentTimelineProvider>: TimelineProvider {
    let provider: Provider
    func placeholder(in context: Context) -> Provider.Entry { provider.placeholder(in: context) }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Provider.Entry) -> Void) {
        Task { completion(await provider.snapshot(for: Provider.Intent(), in: context)) }
    }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Provider.Entry>) -> Void) {
        Task { completion(await provider.timeline(for: Provider.Intent(), in: context)) }
    }
}

public struct AppIntentConfiguration<Intent: WidgetConfigurationIntent, Content: View>: WidgetConfiguration {
    private let configuration: StaticConfiguration<Content>
    public init<Provider: AppIntentTimelineProvider>(kind: String, intent: Intent.Type = Intent.self,
            provider: Provider, @ViewBuilder content: @escaping (Provider.Entry) -> Content)
            where Provider.Intent == Intent {
        configuration = StaticConfiguration(kind: kind, provider: DefaultTimeline(provider: provider),
                                            content: encoreTrackedWidget(kind, content))
    }
    public var body: some WidgetConfiguration { configuration }
}

// The iOS 17 widget-only intent has no perform result. Its conformance
// still has to exist when Swift instantiates a provider's generic metadata.
extension Never: @retroactive IntentResult {
    public var value: Never? { switch self {} }
}

private enum ConfigurationError: Error { case notExecutable }
extension WidgetConfigurationIntent {
    public func perform() async throws -> Never {
        throw ConfigurationError.notExecutable
    }
}
