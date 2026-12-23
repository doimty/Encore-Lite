// Check the weak WidgetKit import before allowing the Swift fixture to call it.
extern void controlMetadata(void) __asm__("_$s9WidgetKit13ControlCenterCMa") __attribute__((weak_import));
int hasControlMetadata(void) { return controlMetadata != 0; }
