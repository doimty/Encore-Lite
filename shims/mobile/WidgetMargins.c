// Which widget is being drawn, for the content margins iOS 17 added around a widget's content.
// Margins are opted out per widget configuration, so the state is kept per kind. WidgetKit evaluates a bundle's
// configurations one after another and renders one entry at a time.
#include <string.h>

#define ENCORE_WIDGET_KINDS 64

static struct { char *kind; int disabled; } kinds[ENCORE_WIDGET_KINDS];
static int count, configured = -1, rendering = -1;

static int encore_widget_kind(const char *kind) {
    for (int i = 0; i < count; i++)
        if (!strcmp(kinds[i].kind, kind)) return i;
    if (count == ENCORE_WIDGET_KINDS) return -1;
    kinds[count].kind = strdup(kind);
    return count++;
}

void encore_widget_configured(const char *kind) { configured = encore_widget_kind(kind); }
void encore_widget_rendering(const char *kind) { rendering = encore_widget_kind(kind); }

// `.contentMarginsDisabled()` follows the initializer of the configuration it modifies.
void encore_widget_disable_margins(void) {
    if (configured >= 0) kinds[configured].disabled = 1;
}

// 0: not drawing a widget; 1: a widget that opted out of margins; 2: a widget that gets them.
int encore_widget_state(void) {
    if (rendering < 0) return 0;
    return kinds[rendering].disabled ? 1 : 2;
}
