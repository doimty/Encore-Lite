// Witness tables that apps name directly. The conformances are resilient on our side (the protocols belong to
// SwiftUI), so the compiler emits no table symbol: reserve one and fill it from the runtime's table at load.
#include <stdint.h>
#include <string.h>

extern const void *swift_conformsToProtocol(const void *type, const void *protocol);

#define WORDS 32
#define TABLE(name, symbol) void *name[WORDS] __asm__(symbol)
#define EXTERN(name, symbol) extern const char name[] __asm__(symbol)

TABLE(doubleAnimatable, "_$sSd7SwiftUI10AnimatableAAWP");
TABLE(neverShapeStyle, "_$ss5NeverO7SwiftUI10ShapeStyleACWP");
TABLE(geometryGroup, "_$s7SwiftUI20_GeometryGroupEffectVAA12ViewModifierAAWP");
TABLE(limitedToolbar, "_$s7SwiftUI33LimitedAvailabilityToolbarContentVAA0eF0AAWP");
TABLE(emptyControl, "_$s7SwiftUI31EmptyControlWidgetConfigurationVAA0deF0AAWP");

EXTERN(doubleType, "_$sSdN");
EXTERN(neverType, "_$ss5NeverON");
EXTERN(geometryGroupType, "_$s7SwiftUI20_GeometryGroupEffectVN");
EXTERN(limitedToolbarType, "_$s7SwiftUI33LimitedAvailabilityToolbarContentVN");
EXTERN(emptyControlType, "_$s7SwiftUI31EmptyControlWidgetConfigurationVN");

EXTERN(animatable, "_$s7SwiftUI10AnimatableMp");
EXTERN(shapeStyle, "_$s7SwiftUI10ShapeStyleMp");
EXTERN(viewModifier, "_$s7SwiftUI12ViewModifierMp");
EXTERN(toolbarContent, "_$s7SwiftUI14ToolbarContentMp");
EXTERN(controlConfiguration, "_$s7SwiftUI26ControlWidgetConfigurationMp");

static void fill(void **table, const void *type, const void *protocol) {
    const void *const *found = swift_conformsToProtocol(type, protocol);
    if (!found) return;
    // ProtocolDescriptor.NumRequirements; the table's first word is its conformance descriptor.
    uint32_t count = ((const uint32_t *)protocol)[4] + 1;
    if (count <= WORDS) memcpy(table, found, count * sizeof(void *));
}

__attribute__((constructor)) static void encore_fill_witness_tables(void) {
    fill(doubleAnimatable, doubleType, animatable);
    fill(neverShapeStyle, neverType, shapeStyle);
    fill(geometryGroup, geometryGroupType, viewModifier);
    fill(limitedToolbar, limitedToolbarType, toolbarContent);
    fill(emptyControl, emptyControlType, controlConfiguration);
}
