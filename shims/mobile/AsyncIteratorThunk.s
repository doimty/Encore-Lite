// Dispatch thunk for AsyncIteratorProtocol.next(isolation:), a requirement
// iOS 16's witness tables never contain. Forward every call to the default
// implementation in AsyncIteratorNext.swift, which calls the iterator's own
// next() witness.
//
// Witness convention: x0 result, x1-x2 isolation, x3 typed-error buffer,
//                     x4 Self, x5 witness table, x20 self, x22 async context.
// Generic convention: x0 result, x1-x2 isolation, x3 Self, x4 witness table,
//                     x5 typed-error buffer.
// The tail call reuses the caller-allocated context, so the async function
// pointer's context size is copied from the default implementation at load
// (AsyncIteratorThunkSize.c).
.text
.p2align 2
.globl _$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj
_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj:
    mov x16, x3
    mov x3, x4
    mov x4, x5
    mov x5, x16
    b _$sScIsE4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKF

.data
.p2align 2
.globl _$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTjTu
_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTjTu:
    .long _$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj - .
    .long 256  // generous fallback; replaced by the exact size at load
