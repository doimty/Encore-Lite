// The two thread-local accessors of swift-6.4.2 stdlib/public/Observation/Sources/Observation/ThreadLocal.cpp.
// The slot is Swift's reserved key for observation (swift::tls_key::observation_transaction, 106): the ported
// SwiftUI reads and writes it inline, so a key of our own left it never learning what a view had read and no
// @Observable change redrew anything. iOS 16's libswiftCore does not use the slot.
#include <stdint.h>
enum { ENCORE_OBSERVATION_SLOT = 106 };
static inline void **slot(void) {
    uintptr_t base;
    __asm__("mrs %0, TPIDRRO_EL0" : "=r"(base));
    return (void **)(base & ~(uintptr_t)7) + ENCORE_OBSERVATION_SLOT;
}
__attribute__((visibility("hidden"), swiftcall)) void *_swift_observation_tls_get(void) { return *slot(); }
__attribute__((visibility("hidden"), swiftcall)) void _swift_observation_tls_set(void *value) { *slot() = value; }
