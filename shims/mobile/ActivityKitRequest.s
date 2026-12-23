// Activity<A>.request(attributes:content:pushType:style:) (iOS 18) forwards to
// the iOS 16.2 request(attributes:content:pushType:). The arguments are passed
// identically (x0 attributes, x1 content, x2 push type, x20 Activity<A>
// metatype); the extra style argument in x3 is dropped. Weak, so images that
// never load ActivityKit don't need it.
.text
.p2align 2
.globl _$s11ActivityKit0A0C7request10attributes7content8pushType5styleACyxGx_AA0A7ContentVy0I5StateQzGAA04PushG0VSgAA0A5StyleOtKFZ
_$s11ActivityKit0A0C7request10attributes7content8pushType5styleACyxGx_AA0A7ContentVy0I5StateQzGAA04PushG0VSgAA0A5StyleOtKFZ:
    adrp x16, _$s11ActivityKit0A0C7request10attributes7content8pushTypeACyxGx_AA0A7ContentVy0H5StateQzGAA04PushG0VSgtKFZ@GOTPAGE
    ldr x16, [x16, _$s11ActivityKit0A0C7request10attributes7content8pushTypeACyxGx_AA0A7ContentVy0H5StateQzGAA04PushG0VSgtKFZ@GOTPAGEOFF]
    br x16
.weak_reference _$s11ActivityKit0A0C7request10attributes7content8pushTypeACyxGx_AA0A7ContentVy0H5StateQzGAA04PushG0VSgtKFZ

// static Activity<A>.pushToStartTokenUpdates (iOS 17.2): an empty
// PushTokenUpdates, returned indirectly through x8.
.p2align 2
.globl _$s11ActivityKit0A0C23pushToStartTokenUpdatesAC04PushfG0Vyx_GvgZ
_$s11ActivityKit0A0C23pushToStartTokenUpdatesAC04PushfG0Vyx_GvgZ:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x8, [sp, #16]
    bl _encore_finished_token_publisher_box
    ldr x8, [sp, #16]
    str x0, [x8]
    ldp x29, x30, [sp], #32
    ret
