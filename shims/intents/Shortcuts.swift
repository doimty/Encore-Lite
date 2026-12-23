import AppIntents
import Foundation

// iOS 17.4 groups shortcuts into arrays before combining the result builder.
extension AppShortcutsBuilder {
    @_silgen_name("$s10AppIntents0A16ShortcutsBuilderO15buildExpressionySayAA0A8ShortcutVGAFFZ")
    public static func encoreExpression(_ component: AppShortcut) -> [AppShortcut] {
        [component]
    }
    @_silgen_name("$s10AppIntents0A16ShortcutsBuilderO10buildBlockySayAA0A8ShortcutVGAGd_tFZ")
    public static func encoreBlock(_ components: [AppShortcut]...) -> [AppShortcut] {
        components.flatMap { $0 }
    }
}

extension AppShortcut {
    @_silgen_name("$s10AppIntents0A8ShortcutV6intent7phrases10shortTitle15systemImageNameACx_SayAA0aC6PhraseVyxGG10Foundation23LocalizedStringResourceVSSYttcAA0A6IntentRzlufC")
    public init<I: AppIntent>(encoreIntent intent: I, phrases: [AppShortcutPhrase<I>],
                              shortTitle: LocalizedStringResource, systemImageName: String) {
        self.init(intent: intent, phrases: phrases, shortTitle: Optional(shortTitle), systemImageName: nil)
    }
}

extension AppIntent {
    public static var encoreDiscoverable: Bool {
        @_silgen_name("$s10AppIntents0A6IntentPAAE14isDiscoverableSbvgZ")
        get { true }
    }
}
