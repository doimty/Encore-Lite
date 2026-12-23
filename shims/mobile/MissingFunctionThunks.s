// One 8-byte thunk per filled slot (see MissingFunctions.c). Entered through the
// app's own call stub, so x0-x7/x8 still hold the caller's arguments; they are not
// needed because the answer is always zero. x16 carries the thunk's index.
    .text
    .p2align 3
    .globl _encoreMissingThunks
_encoreMissingThunks:
    .set index, 0
    .rept 4096
    mov x16, #index
    b _encoreMissingCommon
    .set index, index + 1
    .endr

    .p2align 2
_encoreMissingCommon:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w16
    bl _encoreMissingCalled
    ldp x29, x30, [sp], #16
    mov x1, #0
    mov x2, #0
    mov x3, #0
    fmov d0, xzr
    fmov d1, xzr
    ret
