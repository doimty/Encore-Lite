#include <stdio.h>
#include <string.h>
#include <dlfcn.h>

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    // Start with libSystem alone. Preloading frameworks hides missing dependencies.
    void *lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!lib) { puts(dlerror()); return 1; }
    if (!dlsym(lib, "$ss20__StaticArrayStorageCN") || !dlsym(lib, "$s10AppIntents18LiveActivityIntentMp")) return 3;
    puts("Both launch symbols available");
    int present = 0, absent = 0;
    char name[4096];
    while (fgets(name, sizeof name, stdin)) {
        name[strcspn(name,"\r\n")] = 0;
        if (name[0] != '_') return 4;
        if (dlsym(lib, name + 1)) ++present;
        else { ++absent; puts(name); }
    }
    fprintf(stderr, "%d found, %d missing\n", present, absent);
    return absent ? 5 : 0;
}
