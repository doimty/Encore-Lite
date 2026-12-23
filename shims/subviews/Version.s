// Catalyst emits a variant OS query. The shim runs on iOS, where Swift's
// ordinary version predicate gives the native version for the same tuple.
.text
.p2align 2
.globl _$ss33_stdlib_isVariantOSVersionAtLeastyBi1_Bw_BwBwtF
_$ss33_stdlib_isVariantOSVersionAtLeastyBi1_Bw_BwBwtF:
    b _$ss26_stdlib_isOSVersionAtLeastyBi1_Bw_BwBwtF

// Separate symbol namespace keeps the iOS 16 Section available to the adapter.
.globl _$s7EncoreX7SectionVMa
.set _$s7EncoreX7SectionVMa, _$s11EncoreViews7SectionVMa
.globl _$s7EncoreX7SectionVMn
.set _$s7EncoreX7SectionVMn, _$s11EncoreViews7SectionVMn
.globl _$s7EncoreX7SectionVyxq_q0_GAA4ViewA2aERzAaER_AaER0_rlMc
.set _$s7EncoreX7SectionVyxq_q0_GAA4ViewA2aERzAaER_AaER0_rlMc, _$s11EncoreViews7SectionVyxq_q0_G7SwiftUI4ViewAaeFRzAeFR_AeFR0_rlMc
