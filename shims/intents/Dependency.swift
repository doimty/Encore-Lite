import AppIntents

// iOS 16 has no parameter resolution context to supply an IntentProjection.
// Retain the declaration, but use the API's documented absent-context value.
public final class IntentProjection<Intent: AppIntent> {
    private init() {}
}

@propertyWrapper public final class IntentParameterDependency<Intent: AppIntent>: @unchecked Sendable {
    private let parameter: PartialKeyPath<Intent>

    public init<Value, Parameter>(_ key: KeyPath<Intent, Parameter>)
        where Value: _IntentValue & Sendable, Parameter: IntentParameter<Value> {
        parameter = key
    }

    public var wrappedValue: IntentProjection<Intent>? { nil }
}
