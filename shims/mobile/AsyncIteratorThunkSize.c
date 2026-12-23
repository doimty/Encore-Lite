// Give the next(isolation:) dispatch thunk (AsyncIteratorThunk.s) the same
// async context size as the default implementation it tail-calls.
#include <stdint.h>

struct AsyncFunctionPointer {
    int32_t function;
    uint32_t contextSize;
};

extern const struct AsyncFunctionPointer defaultNext
    __asm__("_$sScIsE4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTu");
extern struct AsyncFunctionPointer thunkNext
    __asm__("_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTjTu");

__attribute__((constructor))
static void sizeIteratorThunk(void) {
    thunkNext.contextSize = defaultNext.contextSize;
}
