// Reads "install-path<TAB>symbol" lines on stdin and prints those the running iOS cannot
// resolve. The rewriter uses it for system libraries it has no export list for.
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

int main(void) {
    char line[4096], lastPath[2048] = "";
    void *handle = NULL;
    while (fgets(line, sizeof line, stdin)) {
        line[strcspn(line, "\n")] = 0;
        char *tab = strchr(line, '\t');
        if (!tab) continue;
        *tab = 0;
        const char *path = line, *symbol = tab + 1;
        if (strcmp(path, lastPath)) {
            strlcpy(lastPath, path, sizeof lastPath);
            handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL);
        }
        const char *name = symbol[0] == '_' ? symbol + 1 : symbol;
        if (!handle || !dlsym(handle, name)) printf("%s\t%s\n", path, symbol);
    }
    return 0;
}
