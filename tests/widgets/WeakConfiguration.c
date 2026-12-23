// The widget body refers to both the modifier and its opaque result descriptor.
#include <stdio.h>
#include <dlfcn.h>
#define PREFIX "_$s7SwiftUI19WidgetConfigurationP0C3KitE"
#define MARGINS PREFIX "23_contentMarginsDisabledQryF"
#define REMOVABLE PREFIX "29_containerBackgroundRemovableyQrSbF"
#define IMPORT(id, name) extern const char id __asm__(name) __attribute__((weak_import))
IMPORT(margins, MARGINS);
IMPORT(marginsType, MARGINS "QOMQ");
IMPORT(removable, REMOVABLE);
IMPORT(removableType, REMOVABLE "QOMQ");

// Protocol references can appear inside the conformance descriptor's
// constant records as well as in the global offset table.
#define PROVIDER "_$s9WidgetKit25AppIntentTimelineProviderMp"
IMPORT(timeline, PROVIDER);
#define CONTROL "_$s7SwiftUI13ControlWidgetMp"
#define BODY "_$s4Body7SwiftUI13ControlWidgetPTl"
IMPORT(control, CONTROL);
IMPORT(body, BODY);
static const void *const records[] __attribute__((used, section("__DATA,__const"))) =
    { &timeline, &marginsType, &timeline, &removableType, &control, &body };
__attribute__((noinline)) static const void *readRecord(unsigned i) {
    return ((const void *const volatile *)records)[i];
}

int main(void) {
    const void *values[] = { &margins, &marginsType, &removable, &removableType };
    const char *names[] = { MARGINS, MARGINS "QOMQ", REMOVABLE, REMOVABLE "QOMQ" };
    for (unsigned i = 0; i < sizeof(values) / sizeof(*values); i++) {
        if (!values[i] || values[i] != dlsym(RTLD_DEFAULT, names[i] + 1)) {
            fprintf(stderr, "Missing or mismatched widget reference %s\n", names[i]);
            return 1;
        }
    }
    const char *descriptors[] = { PROVIDER, MARGINS "QOMQ", PROVIDER, REMOVABLE "QOMQ", CONTROL, BODY };
    for (unsigned i = 0; i < sizeof(descriptors) / sizeof(*descriptors); i++) {
        const void *ref = readRecord(i);
        if (!ref || ref != dlsym(RTLD_DEFAULT, descriptors[i] + 1)) {
            fprintf(stderr, "Missing widget constant %s at %u\n", descriptors[i], i);
            return 2;
        }
    }
    puts("Widget constants and repeated provider descriptor resolved");
    puts("Widget configuration modifiers and opaque descriptors resolved");
    return 0;
}
