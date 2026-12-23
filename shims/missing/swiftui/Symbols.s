// Symbols a Swift declaration cannot produce.

// Method descriptors of requirements added to protocols iOS 16 ALREADY HAS. They must be NULL: the Swift runtime
// skips a resilient witness whose requirement is NULL, and stops the process for one that points anywhere outside
// the protocol's own requirements. Do not turn these into stubs.
.macro null_requirement name
.globl \name
.set \name, 0
.endm
// Shape.layoutDirectionBehavior, ShapeStyle.resolve(in:), Layout._makeLayoutView
null_requirement _$s7SwiftUI5ShapeP23layoutDirectionBehaviorAA06LayouteF0OvgTq
null_requirement _$s7SwiftUI10ShapeStyleP7resolve2in8ResolvedQzAA17EnvironmentValuesV_tFTq
null_requirement _$s7SwiftUI6LayoutP05_makeC4View4root6inputs4bodyAA01_E7OutputsVAA11_GraphValueVyxG_AA01_E6InputsVAA01_e4ListI0VAA01_J0V_ANtXEtFZTq
// UIView(Controller)Representable._layoutOptions
null_requirement _$s7SwiftUI29UIViewControllerRepresentableP14_layoutOptionsyAA013_PlatformViewe6LayoutG0V0cD4TypeQzFZTq
null_requirement _$s7SwiftUI19UIViewRepresentableP14_layoutOptionsyAA013_PlatformViewd6LayoutF0V0C4TypeQzFZTq
// TimelineProvider.relevance(), IntentTimelineProvider.relevance()
null_requirement _$s9WidgetKit16TimelineProviderP9relevanceAA0A9RelevanceVyytGyYaFTq
null_requirement _$s9WidgetKit22IntentTimelineProviderP9relevanceAA0A9RelevanceVy0C0QzGyYaFTq

.text
.p2align 2

// Shape.layoutDirectionBehavior defaults to .mirrors: same result register, and the getter has no self.
.globl _$s7SwiftUI5ShapePAAE23layoutDirectionBehaviorAA06LayouteF0Ovg
_$s7SwiftUI5ShapePAAE23layoutDirectionBehaviorAA06LayouteF0Ovg:
	b _$s7SwiftUI23LayoutDirectionBehaviorO7mirrorsACvgZ

// ButtonRepeatBehavior.enabled: the compatibility struct has no storage.
.globl _$s7SwiftUI20ButtonRepeatBehaviorV7enabledACvgZ
_$s7SwiftUI20ButtonRepeatBehaviorV7enabledACvgZ:
	ret

// EnvironmentValues.activityFamily setter: the getter (shims/widgets/Placement.swift) is constant.
.globl _$s7SwiftUI17EnvironmentValuesV9WidgetKitE14activityFamilyAD08ActivityH0Ovs
_$s7SwiftUI17EnvironmentValuesV9WidgetKitE14activityFamilyAD08ActivityH0Ovs:
	ret

// ControlSize.extraLarge: iOS 16's largest case is .large (tag 3 of mini, small, regular, large).
.section __TEXT,__const
.p2align 2
.globl _$s7SwiftUI11ControlSizeO10extraLargeyA2CmFWC
_$s7SwiftUI11ControlSizeO10extraLargeyA2CmFWC:
	.long 3
