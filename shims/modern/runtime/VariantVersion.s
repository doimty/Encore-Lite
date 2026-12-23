// Zippered (macOS + Mac Catalyst) Swift code compiles #available to
// _stdlib_isOSVersionAtLeastOrVariantVersionAtLeast(macOS triple, iOS-variant triple), which iOS libswiftCore
// does not export (observation.o imports it). On iOS the variant triple is the one that applies.
.text
.p2align 2
.globl _$ss042_stdlib_isOSVersionAtLeastOrVariantVersiondE0yBi1_Bw_BwBwBwBwBwtF
_$ss042_stdlib_isOSVersionAtLeastOrVariantVersiondE0yBi1_Bw_BwBwBwBwBwtF:
    mov x0, x3
    mov x1, x4
    mov x2, x5
    b _$ss26_stdlib_isOSVersionAtLeastyBi1_Bw_BwBwtF
