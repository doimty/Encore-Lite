// The Swift signal overlay split from Darwin in iOS 18. The four getters
// are re-exported from the phone's existing Swift Darwin overlay. This is
// only the linker anchor used when Swift imports the signal module.
const unsigned char encore_signal_anchor __asm__("__swift_FORCE_LOAD_$_swift_signal") = 0;
