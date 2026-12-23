// Apple's names for EncoreResolverSpecification (AppIntents.swift).

// ResolverSpecificationBuilder<P>.Specification: metadata accessor (its generic
// arguments are ignored), nominal type descriptor, ResolverSpecification
// conformance.
.globl _$s10AppIntents28ResolverSpecificationBuilderO0D0VMa
.set _$s10AppIntents28ResolverSpecificationBuilderO0D0VMa, _$s10AppIntents27EncoreResolverSpecificationVMa
.globl _$s10AppIntents28ResolverSpecificationBuilderO0D0VMn
.set _$s10AppIntents28ResolverSpecificationBuilderO0D0VMn, _$s10AppIntents27EncoreResolverSpecificationVMn
.globl _$s10AppIntents28ResolverSpecificationBuilderO0D0Vyx_qd__qd_0_qd_0_Qp_QPGAA0cD0AAMc
.set _$s10AppIntents28ResolverSpecificationBuilderO0D0Vyx_qd__qd_0_qd_0_Qp_QPGAA0cD0AAMc, _$s10AppIntents27EncoreResolverSpecificationVAA0dE0AAMc

// static buildPartialBlock<each A, R>(accumulated:next:). Apple passes
//   x0 accumulated, x1 next, x2 pack count, x3 Property, x4 A pack,
//   x5 R, x6 Property witness, x7 A witness pack, [sp] R witness
// and returns in x8. encoreResolverAppend takes (x0, x1, R, R witness).
.text
.p2align 2
.globl _$s10AppIntents28ResolverSpecificationBuilderO17buildPartialBlock11accumulated4nextAC0D0Vyx_xqd__qd__Qp_qd_0_QPGAHyx_xqd__qd__Qp_QPG_qd_0_tRvd__AA0C0Rd__AaKRd_0_r0_lFZ
_$s10AppIntents28ResolverSpecificationBuilderO17buildPartialBlock11accumulated4nextAC0D0Vyx_xqd__qd__Qp_qd_0_QPGAHyx_xqd__qd__Qp_QPG_qd_0_tRvd__AA0C0Rd__AaKRd_0_r0_lFZ:
    mov x2, x5
    ldr x3, [sp]
    b _encoreResolverAppend

// AppIntent.isDiscoverable is not a requirement of iOS 16's protocol. A null
// method descriptor makes the Swift runtime skip the app's witness; any other
// address would be indexed as a witness table slot.
.globl _$s10AppIntents0A6IntentP14isDiscoverableSbvgZTq
.set _$s10AppIntents0A6IntentP14isDiscoverableSbvgZTq, 0
