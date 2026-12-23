import AppIntents
import Foundation

extension IntentParameter where Value.ValueType: AppEntity {
    // iOS 16 supports an options provider without the extra default value.
    @_silgen_name("$s10AppIntents15IntentParameterCA2A0A6Entity9ValueTypeRpzrlE5title11description7default07requestF6Dialog0k14DisambiguationL023inputConnectionBehavior15optionsProviderACyxG10Foundation23LocalizedStringResourceV_AQSg09UnwrappedG0QzSgAA0cL0VSgAxA05InputoP0OYtqd__tcAA014DynamicOptionsR0Rd__07DefaultF0_AEQYd__AFRSlufC")
    public convenience init<Provider: DynamicOptionsProvider>(
        encoreTitle title: LocalizedStringResource, description: LocalizedStringResource?,
        defaultValue: Value.UnwrappedType?, requestValueDialog: IntentDialog?,
        requestDisambiguationDialog: IntentDialog?, inputConnectionBehavior: InputConnectionBehavior,
        optionsProvider: Provider
    ) where Provider.DefaultValue.ValueType == Value.ValueType {
        self.init(title: title, description: description, requestValueDialog: requestValueDialog,
                  requestDisambiguationDialog: requestDisambiguationDialog,
                  inputConnectionBehavior: .default, optionsProvider: optionsProvider)
    }
}
