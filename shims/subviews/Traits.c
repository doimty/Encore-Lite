#include "../uikit/Traits.h"

// This translation unit belongs only to the explicitly linked app library.
__attribute__((constructor))
static void install_app_traits(void) { install_ui_traits(); }

#include <errno.h>
int encore_get_errno(void) __asm__("_$s6Darwin5errnos5Int32Vvg");
int encore_get_errno(void) { return errno; }
void encore_set_errno(int value) __asm__("_$s6Darwin5errnos5Int32Vvs");
void encore_set_errno(int value) { errno = value; }

#include <stdio.h>
FILE *encore_stderr_stream(void) __asm__("_$s6Darwin6stderrSpySo7__sFILEVGvg");
FILE *encore_stderr_stream(void) { return stderr; }

#include <CoreGraphics/CGPath.h>
CGPathRef encore_subtract_path(CGPathRef path, CGPathRef mask, _Bool evenOdd) {
    return CGPathCreateCopyBySubtractingPath(path, mask, evenOdd);
}
