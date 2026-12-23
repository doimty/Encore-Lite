// Build real witness table layouts against the iOS 16 base protocols.
// These declarations don't add services or register any intent.
import AppIntents

public protocol LiveActivityIntent: SystemIntent {}
public protocol AudioRecordingIntent: SystemIntent {}
public protocol AssistantIntent: AppIntent {}
public protocol AssistantEntity: AppEntity {}
public protocol AssistantEnum: AppEnum {}
public protocol WidgetConfigurationIntent: AppIntent {
    associatedtype NeverResult where NeverResult == Never
}
public protocol AssistantSchemaIntent: AssistantIntent {
    static var isAssistantOnly: Bool { get }
}
public protocol AssistantSchemaEntity: AssistantEntity {
    static var isAssistantOnly: Bool { get }
}
public protocol AssistantSchemaEnum: AssistantEnum {
    static var isAssistantOnly: Bool { get }
}
public protocol SetValueIntent<ValueType>: AppIntent {
    associatedtype ValueType: _IntentValue
    var value: ValueType { get set }
}
public protocol _IntentValueRepresentable: _IntentValue {
    static var allIntentValueTypes: [any _IntentValue.Type] { get }
    var asIntentValue: any _IntentValue { get }
}
public protocol CustomURLRepresentationParameterConvertible {
    var urlRepresentationParameter: String? { get async }
}

import CoreSpotlight
public protocol IndexedEntity: AppEntity {
    var attributeSet: CSSearchableItemAttributeSet { get }
    var hideInSpotlight: Bool { get }
}
public struct EnumURLRepresentation<Value: AppEnum>: ExpressibleByStringLiteral {
    public let pattern: String
    public init(stringLiteral value: String) { pattern = value }
}
public protocol URLRepresentableEnum: AppEnum, CustomURLRepresentationParameterConvertible {
    static var urlRepresentation: EnumURLRepresentation<Self> { get }
}

extension AssistantSchemaEnum {
    public static var isAssistantOnly: Bool { false }
}
extension AssistantSchemaIntent {
    public static var isAssistantOnly: Bool { false }
}
extension AssistantSchemaEntity {
    public static var isAssistantOnly: Bool { false }
}

public protocol AudioPlaybackIntent: SystemIntent {}
public protocol ControlConfigurationIntent: AppIntent {
    associatedtype NeverResult where NeverResult == Never
}
