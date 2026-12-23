// ActivityState.pending (iOS 17) does not exist on iOS 16. Clients compare an
// activity's state tag with this enum-case constant; no iOS 16 state has this
// tag, so an activity is never reported as pending.
#include <stdint.h>
__attribute__((visibility("default")))
const int32_t encoreActivityStatePending __asm__("_$s11ActivityKit0A5StateO7pendingyA2CmFWC") = 0x7fffffff;
