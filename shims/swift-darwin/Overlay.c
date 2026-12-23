// Swift clients emit a weak module link anchor for each split overlay.
const unsigned char overlay_anchor __asm__("__swift_FORCE_LOAD_$_swift_" OVERLAY) = 0;
