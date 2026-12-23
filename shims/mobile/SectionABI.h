// SwiftUI.Section gained an optional expansion binding in iOS 17.
// Its metadata, constructors and View witness must agree on the layout.
// Only a client of the newer expansion initializer needs this family.
#pragma once
#include <stdint.h>
#include <string.h>
#define SECTION_CREATE "6create10isExpanded7content6header6footerACyxq_q0_GAA7BindingVySbGSg_q_xq0_tFZ"
#define SECTION_HEADER "A2A4ViewRzAaDR_AA05EmptyD0VRs0_rlE6header7contentACyxq_AFGx_q_yXEtcfC"
#define SECTION_VIEW "yxq_q0_GAA4ViewA2aERzAaER_AaER0_rlMc"
#define LEGACY_SECTION "_$s7SwiftUI7SectionV"
#define EXPANDED_SECTION "_$s7EncoreX7SectionV"
#ifndef ENCORE_MODERN
#define DECLARE_SECTION(key, suffix) \
    extern const char legacy##key __asm__(LEGACY_SECTION suffix); \
    extern const char expanded##key __asm__(EXPANDED_SECTION suffix);
DECLARE_SECTION(SectionType, "Ma")
DECLARE_SECTION(SectionName, "Mn")
DECLARE_SECTION(SectionView, SECTION_VIEW)
DECLARE_SECTION(SectionHeader, SECTION_HEADER)
#undef DECLARE_SECTION
extern const char expandedSectionCreate __asm__(EXPANDED_SECTION SECTION_CREATE);
#endif

#ifdef ENCORE_MODERN
// Apps on iOS 27 SwiftUI (EncoreModern) get the real Section; nothing to swap.
static uintptr_t expandedSection(const char *name, uintptr_t old) { (void)name; (void)old; return 0; }
#else
static uintptr_t expandedSection(const char *name, uintptr_t old) {
    if (!old && !strcmp(name, LEGACY_SECTION SECTION_CREATE)) return (uintptr_t)&expandedSectionCreate;
#define SECTION_MATCH(key, suffix) \
    if (old == (uintptr_t)&legacy##key && !strcmp(name, LEGACY_SECTION suffix)) return (uintptr_t)&expanded##key;
    SECTION_MATCH(SectionType, "Ma")
    SECTION_MATCH(SectionName, "Mn")
    SECTION_MATCH(SectionView, SECTION_VIEW)
    SECTION_MATCH(SectionHeader, SECTION_HEADER)
#undef SECTION_MATCH
    return 0;
}
#endif
