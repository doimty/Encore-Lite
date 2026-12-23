import AppIntents
import Foundation
import UniformTypeIdentifiers

// The old Swift source declarations require compile-time constants.
// These imports describe their actual iOS 16 ABI and preserve runtime
// defaults, dialogs, enum choices and content-type restrictions.

extension IntentParameter where Value.ValueType: AppEntity {
    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A6Entity9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehaviorACyxG10Foundation23LocalizedStringResourceV_APSg09UnwrappedG0QzSgYtAA0cL0VSgAwA05InputoP0OYttcfC")
    private convenience init(ios16Title title: LocalizedStringResource, description: LocalizedStringResource?,
        default defaultValue: Value.UnwrappedType?, requestValueDialog: IntentDialog?,
        requestDisambiguationDialog: IntentDialog?, inputConnectionBehavior: InputConnectionBehavior)

    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A6Entity9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehaviorACyxG10Foundation23LocalizedStringResourceV_APSg09UnwrappedG0QzSgAA0cL0VSgAwA05InputoP0OYttcfC")
    public convenience init(encoreTitle title: LocalizedStringResource, description: LocalizedStringResource?,
        defaultValue: Value.UnwrappedType?, requestValueDialog: IntentDialog?,
        requestDisambiguationDialog: IntentDialog?, inputConnectionBehavior: InputConnectionBehavior) {
        self.init(ios16Title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog,
                  requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior)
    }

    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A6Entity9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehavior5queryACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgYtAA0cL0VSgAxA05InputoP0OYtqd__tcAA0E5QueryRd__0E0Qyd__AFRSlufC")
    private convenience init<Query: EntityQuery>(ios16Title title: LocalizedStringResource, description: LocalizedStringResource?,
        default defaultValue: Value.UnwrappedType?, requestValueDialog: IntentDialog?,
        requestDisambiguationDialog: IntentDialog?, inputConnectionBehavior: InputConnectionBehavior,
        query: Query) where Query.Entity == Value.ValueType

    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A6Entity9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehavior5queryACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgAA0cL0VSgAxA05InputoP0OYtqd__tcAA0E5QueryRd__0E0Qyd__AFRSlufC")
    public convenience init<Query: EntityQuery>(encoreTitle title: LocalizedStringResource, description: LocalizedStringResource?,
        defaultValue: Value.UnwrappedType?, requestValueDialog: IntentDialog?,
        requestDisambiguationDialog: IntentDialog?, inputConnectionBehavior: InputConnectionBehavior,
        query: Query) where Query.Entity == Value.ValueType {
        self.init(ios16Title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog,
                  requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior,
                  query: query)
    }
}

extension IntentParameter where Value.ValueType == IntentFile {
    @_silgen_name("$s10AppIntents15IntentParameterCA2A0C4FileV9ValueTypeRtzrlE5title11description7default09supportedG11Identifiers07requestF6Dialog23inputConnectionBehaviorACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgYtSaySSGYtAA0cN0VSgAA05InputpQ0OYttcfC")
    private convenience init(ios16Title title: LocalizedStringResource, description: LocalizedStringResource?,
        default defaultValue: Value.UnwrappedType?, supportedTypeIdentifiers: [String], requestValueDialog: IntentDialog?,
        inputConnectionBehavior: InputConnectionBehavior)

    @_silgen_name("$s10AppIntents15IntentParameterCA2A0C4FileV9ValueTypeRtzrlE5title11description7default21supportedContentTypes07requestF6Dialog23inputConnectionBehaviorACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgSay07UniformG11Identifiers6UTTypeVGAA0cO0VSgAA05InputqR0OYttcfC")
    public convenience init(encoreTitle title: LocalizedStringResource, description: LocalizedStringResource?,
        defaultValue: Value.UnwrappedType?, supportedContentTypes: [UTType], requestValueDialog: IntentDialog?,
        inputConnectionBehavior: InputConnectionBehavior) {
        self.init(ios16Title: title, description: description, default: defaultValue,
                  supportedTypeIdentifiers: supportedContentTypes.map(\.identifier),
                  requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
    }
}

extension IntentParameter where Value.ValueType: AppEnum {
    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A4Enum9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehavior15supportedValuesACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgYtAA0cL0VSgAxA05InputoP0OYtSayAFGtcfC")
    private convenience init(ios16Title title: LocalizedStringResource, description: LocalizedStringResource?, default defaultValue: Value.UnwrappedType?,
        requestValueDialog: IntentDialog?, requestDisambiguationDialog: IntentDialog?,
        inputConnectionBehavior: InputConnectionBehavior, supportedValues: [Value.ValueType])

    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A4Enum9ValueTypeRpzrlE11description7default07requestF6Dialog0j14DisambiguationK023inputConnectionBehavior15supportedValuesACyxG10Foundation23LocalizedStringResourceVSg_09UnwrappedG0QzSgYtAA0cK0VSgAwA05InputnO0OYtSayAFGtcfC")
    public convenience init(encoreDescription description: LocalizedStringResource?, defaultValue: Value.UnwrappedType?,
        requestValueDialog: IntentDialog?, requestDisambiguationDialog: IntentDialog?,
        inputConnectionBehavior: InputConnectionBehavior, supportedValues: [Value.ValueType]) {
        self.init(ios16Title: Value.ValueType.typeDisplayRepresentation.name, description: description,
                  default: defaultValue, requestValueDialog: requestValueDialog,
                  requestDisambiguationDialog: requestDisambiguationDialog,
                  inputConnectionBehavior: inputConnectionBehavior, supportedValues: supportedValues)
    }
}
