// Read-only compatibility check for a thin arm64 iOS image. Read only load
// commands and the import-name table. Do not load the app or any of its
// bundled frameworks. Only open the fixed public OS libraries below.
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <mach-o/fixup-chains.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const char *name, *path;
    void *handle, *overlay;
    unsigned strong, unavailable, weak, alternate;
    bool attempted;
} Library;

#define FRAMEWORK(n) {#n, "/System/Library/Frameworks/" #n ".framework/" #n}
#define SWIFT(n) {"libswift" #n, "/usr/lib/swift/libswift" #n ".dylib"}
static Library libs[] = {
    FRAMEWORK(AppIntents), FRAMEWORK(Foundation), FRAMEWORK(UIKit), FRAMEWORK(SwiftUI),
    FRAMEWORK(ActivityKit), FRAMEWORK(WidgetKit), FRAMEWORK(CoreGraphics), FRAMEWORK(CoreFoundation),
    FRAMEWORK(Combine), FRAMEWORK(PhotosUI), FRAMEWORK(MapKit), FRAMEWORK(AVFoundation),
    FRAMEWORK(StoreKit), FRAMEWORK(UniformTypeIdentifiers), FRAMEWORK(Charts),
    SWIFT(Core), SWIFT(_Concurrency), SWIFT(Dispatch), SWIFT(UIKit), SWIFT(Darwin),
    SWIFT(Observation), SWIFT(Synchronization), SWIFT(_signal),
    FRAMEWORK(AVFAudio), FRAMEWORK(AVKit), FRAMEWORK(Accelerate), FRAMEWORK(Accessibility),
    FRAMEWORK(AdServices), FRAMEWORK(AppTrackingTransparency), FRAMEWORK(AuthenticationServices),
    FRAMEWORK(CFNetwork), FRAMEWORK(CallKit), FRAMEWORK(CarPlay), FRAMEWORK(Contacts),
    FRAMEWORK(ContactsUI), FRAMEWORK(CoreData), FRAMEWORK(CoreHaptics), FRAMEWORK(CoreImage),
    FRAMEWORK(CoreLocation), FRAMEWORK(CoreMedia), FRAMEWORK(CoreMotion), FRAMEWORK(CoreServices),
    FRAMEWORK(CoreSpotlight), FRAMEWORK(CoreTelephony), FRAMEWORK(CoreText), FRAMEWORK(CoreTransferable),
    FRAMEWORK(CoreVideo), FRAMEWORK(CryptoKit), FRAMEWORK(CryptoTokenKit), FRAMEWORK(DeveloperToolsSupport),
    FRAMEWORK(DeviceCheck), FRAMEWORK(EventKit), FRAMEWORK(EventKitUI), FRAMEWORK(GameController),
    FRAMEWORK(HealthKit), FRAMEWORK(HomeKit), FRAMEWORK(ImageIO), FRAMEWORK(Intents),
    FRAMEWORK(JavaScriptCore), FRAMEWORK(LinkPresentation), FRAMEWORK(LocalAuthentication),
    FRAMEWORK(MediaPlayer), FRAMEWORK(MediaToolbox), FRAMEWORK(MessageUI), FRAMEWORK(Metal),
    FRAMEWORK(MetalKit), FRAMEWORK(MetricKit), FRAMEWORK(NaturalLanguage), FRAMEWORK(Network),
    FRAMEWORK(PDFKit), FRAMEWORK(PencilKit), FRAMEWORK(Photos), FRAMEWORK(QuartzCore),
    FRAMEWORK(QuickLook), FRAMEWORK(QuickLookThumbnailing), FRAMEWORK(SafariServices),
    FRAMEWORK(Security), FRAMEWORK(Symbols), FRAMEWORK(SystemConfiguration), FRAMEWORK(UserNotifications),
    FRAMEWORK(VideoToolbox), FRAMEWORK(Vision), FRAMEWORK(VisionKit), FRAMEWORK(WatchConnectivity),
    FRAMEWORK(WebKit), FRAMEWORK(_AVKit_SwiftUI), FRAMEWORK(_AppIntents_SwiftUI),
    FRAMEWORK(_AppIntents_UIKit), FRAMEWORK(_AuthenticationServices_SwiftUI), FRAMEWORK(_StoreKit_SwiftUI),
    SWIFT(AVFoundation), SWIFT(CoreAudio), SWIFT(CoreFoundation), SWIFT(CoreLocation), SWIFT(CoreMedia),
    SWIFT(Intents), SWIFT(NaturalLanguage), SWIFT(ObjectiveC), SWIFT(QuartzCore), SWIFT(RegexBuilder),
    SWIFT(UniformTypeIdentifiers), SWIFT(WebKit), SWIFT(XPC), SWIFT(_StringProcessing), SWIFT(_errno),
    SWIFT(_stdio), SWIFT(os),
    {"libSystem", "/usr/lib/libSystem.B.dylib"}, {"libobjc", "/usr/lib/libobjc.A.dylib"},
    {"libc++", "/usr/lib/libc++.1.dylib"}, {"libz", "/usr/lib/libz.1.dylib"},
    {"libbz2", "/usr/lib/libbz2.1.0.dylib"}, {"libsqlite3", "/usr/lib/libsqlite3.dylib"},
    {"libcompression", "/usr/lib/libcompression.dylib"}
};
#define COUNT(a) (sizeof(a)/sizeof(*(a)))
static Library dynamic_libs[4097];
static void fail(const char *why) {
    fprintf(stderr, "%s\n", why);
    exit(1);
}
static void *read_at(FILE *file, size_t offset, size_t size) {
    if (size == 0 || size > 32 * 1024 * 1024) fail("Unsupported metadata size");
    void *data = malloc(size);
    if (!data || fseek(file, offset, SEEK_SET) || fread(data, 1, size, file) != size)
        fail("Incomplete metadata");
    return data;
}

// Mach-O's lazy binder has no leading underscore. dlsym would add one.
// Keep a required libSystem import in this checker to verify it at startup.
extern void native_binder(void) __asm__("dyld_stub_binder");
static void (*const volatile linkedBinder)(void) = native_binder;

static void check(Library *lib, const char *symbol, bool weak) {
    if (weak) { ++lib->weak; return; }
    ++lib->strong;
    if (!lib->attempted) {
        lib->attempted = true;
        lib->handle = dlopen(lib->path, RTLD_LAZY | RTLD_LOCAL);
        if (!strncmp(lib->path, "/System/", 8)) {
            char path[256];
            snprintf(path, sizeof path, "/usr/lib/swift/libswift%s.dylib", lib->name);
            lib->overlay = dlopen(path, RTLD_LAZY | RTLD_LOCAL);
        }
    }
    if (!lib->handle) {
        printf("unavailable\t%s\t%s\n", lib->name, symbol);
        return;
    }
    if (!strcmp(lib->name, "libSystem") && !strcmp(symbol, "dyld_stub_binder") && linkedBinder) {
        puts("linked\tlibSystem\tdyld_stub_binder");
        return;
    }
    const char *key = symbol + (symbol[0] == '_');
    if (dlsym(lib->handle, key)) return;
    if (strpbrk(symbol, "\r\n\t")) fail("Invalid symbol name");
    ++lib->unavailable;
    if (lib->overlay && dlsym(lib->overlay, key)) {
        printf("overlay\t%s\t%s\n", lib->name, symbol);
        ++lib->alternate;
        return;
    }
    printf("unresolved\t%s\t%s\n", lib->name, symbol);
}

int main(int argc, char **argv) {
    bool providers = argc == 3 && !strcmp(argv[2], "--providers");
    bool resolve_all = argc == 3 && !strcmp(argv[2], "--all");
    if (argc != 2 && !providers && !resolve_all)
        fail("Supply a single executable path and optionally --providers or --all");
    FILE *file = fopen(argv[1], "rb");
    if (!file) fail("Cannot open image");
    struct mach_header_64 h;
    if (fread(&h, sizeof h, 1, file) != 1 || h.magic != MH_MAGIC_64 ||
        h.cputype != CPU_TYPE_ARM64 || h.ncmds > 4096) fail("Expected thin arm64 image");
    printf("linkage\t%s\n", (h.flags & MH_TWOLEVEL) ? "two-level" : "flat");
    const char *commands = read_at(file, sizeof h, h.sizeofcmds);
    Library *index[4097] = {0};
    const char *locations[4097] = {0};
    unsigned required[4097] = {0};
    size_t pos = 0, ordinal = 0;
    struct linkedit_data_command table = {0};
    struct symtab_command symbols = {0};
    struct dysymtab_command dynamic = {0};
    for (unsigned i = 0; i < h.ncmds; ++i) {
        if (h.sizeofcmds - pos < sizeof(struct load_command)) fail("Short load command");
        const struct load_command *lc = (const void *)(commands + pos);
        if (lc->cmdsize < sizeof *lc || lc->cmdsize > h.sizeofcmds - pos || lc->cmdsize % 8)
            fail("Invalid load command");
        switch (lc->cmd) {
        case LC_CODE_SIGNATURE:
            puts("signature\tpresent");
            break;
        case LC_ENCRYPTION_INFO_64: {
            const struct encryption_info_command_64 *e = (const void *)lc;
            if (lc->cmdsize < sizeof *e) fail("Invalid distribution metadata");
            printf("encrypted\t%s\n", e->cryptid ? "yes" : "no");
            break;
        }
        case LC_LOAD_DYLIB: case LC_LOAD_WEAK_DYLIB: case LC_REEXPORT_DYLIB:
        case LC_LOAD_UPWARD_DYLIB: case LC_LAZY_LOAD_DYLIB: {
            const struct dylib_command *d = (const void *)lc;
            if (lc->cmdsize < sizeof *d || d->dylib.name.offset >= lc->cmdsize) fail("Invalid library");
            const char *path = commands + pos + d->dylib.name.offset;
            if (!memchr(path, 0, lc->cmdsize - d->dylib.name.offset)) fail("Invalid library name");
            ++ordinal;
            locations[ordinal] = path;
            for (size_t k = 0; k < COUNT(libs); ++k)
                if (!strcmp(path, libs[k].path)) index[ordinal] = &libs[k];
            if (resolve_all && !index[ordinal] &&
                (!strncmp(path, "/System/Library/", 16) || !strncmp(path, "/usr/lib/", 9))) {
                Library *lib = &dynamic_libs[ordinal];
                lib->path = path;
                const char *slash = strrchr(path, '/');
                lib->name = slash ? slash + 1 : path;
                index[ordinal] = lib;
            }
            break;
        }
        case LC_SYMTAB:
            if (lc->cmdsize < sizeof symbols) fail("Short symbol table command");
            memcpy(&symbols, lc, sizeof symbols);
            break;
        case LC_DYSYMTAB:
            if (lc->cmdsize < sizeof dynamic) fail("Short dynamic symbol table command");
            memcpy(&dynamic, lc, sizeof dynamic);
            break;
        case LC_DYLD_CHAINED_FIXUPS:
            if (lc->cmdsize < sizeof table) fail("Short import table command");
            memcpy(&table, lc, sizeof table);
            break;
        }
        pos += lc->cmdsize;
    }
    // Older images can use dyld bind opcodes. Their undefined external
    // symbol records identify the provider, weak flag and lazy references.
    // Never consult local symbols or read any implementation bytes.
    bool chained = table.cmd == LC_DYLD_CHAINED_FIXUPS;
    size_t width, length, count;
    const char *imports, *names;
    if (chained) {
        if (table.datasize < sizeof(struct dyld_chained_fixups_header)) fail("Short import metadata");
        const struct dyld_chained_fixups_header *meta = read_at(file, table.dataoff, sizeof *meta);
        if (meta->fixups_version || meta->symbols_format ||
            meta->imports_format < 1 || meta->imports_format > 3) fail("Unsupported import format");
        width = meta->imports_format == 3 ? 16 : meta->imports_format == 2 ? 8 : 4;
        count = meta->imports_count;
        size_t bytes = width * count;
        if (meta->imports_offset > table.datasize || bytes > table.datasize - meta->imports_offset ||
            meta->symbols_offset >= table.datasize) fail("Invalid import metadata");
        imports = read_at(file, (size_t)table.dataoff + meta->imports_offset, bytes);
        length = table.datasize - meta->symbols_offset;
        names = read_at(file, (size_t)table.dataoff + meta->symbols_offset, length);
        puts("imports\tchained");
    } else {
        if (symbols.cmd != LC_SYMTAB || dynamic.cmd != LC_DYSYMTAB || !(h.flags & MH_TWOLEVEL))
            fail("No two-level import metadata");
        if (dynamic.iundefsym > symbols.nsyms || dynamic.nundefsym > symbols.nsyms - dynamic.iundefsym)
            fail("Invalid undefined symbol range");
        width = sizeof(struct nlist_64);
        count = dynamic.nundefsym;
        imports = read_at(file, symbols.symoff + width * dynamic.iundefsym, width * count);
        length = symbols.strsize;
        names = read_at(file, symbols.stroff, length);
        puts("imports\tundefined-external");
    }
    fclose(file);
    unsigned lazyCount = 0;
    for (size_t i = 0; i < count; ++i) {
        unsigned n;
        size_t start;
        bool weak;
        if (chained) {
            uint64_t info = 0;
            bool wide = width == 16;
            memcpy(&info, imports + i * width, wide ? 8 : 4);
            n = info & (wide ? 65535 : 255);
            start = info >> (wide ? 32 : 9);
            weak = (info >> (wide ? 16 : 8)) & 1;
        } else {
            const struct nlist_64 *ref = (const void *)(imports + i * width);
            if ((ref->n_type & (N_STAB | N_TYPE | N_EXT)) != (N_UNDF | N_EXT)) continue;
            if ((ref->n_desc & REFERENCE_TYPE) == REFERENCE_FLAG_UNDEFINED_LAZY) {
                ++lazyCount;
                continue;
            }
            n = GET_LIBRARY_ORDINAL(ref->n_desc);
            start = ref->n_un.n_strx;
            weak = (ref->n_desc & N_WEAK_REF) != 0;
        }
        if (!n || n > ordinal || (!providers && !index[n])) continue;
        if (start >= length || !memchr(names + start, 0, length - start)) fail("Invalid symbol name");
        if (strpbrk(names + start, "\r\n\t")) fail("Invalid symbol name");
        if (providers) {
            if (weak) continue;
            ++required[n];
            const char *symbol = names + start;
            if (!strcmp(symbol, "_$ss20__StaticArrayStorageCN") ||
                !strcmp(symbol, "_$s10AppIntents18LiveActivityIntentMp") ||
                (index[n] && (!strcmp(index[n]->name, "libswiftSynchronization") ||
                              !strcmp(index[n]->name, "libswiftObservation"))))
                printf("binding\t%s\t%s\n", locations[n], symbol);
        } else check(index[n], names + start, weak);
    }
    if (lazyCount) printf("lazy-excluded\t%u\n", lazyCount);
    for (size_t i = 1; providers && i <= ordinal; ++i) {
        if (strpbrk(locations[i], "\r\n\t")) fail("Invalid library name");
        printf("provider\t%s\t%u\n", locations[i], required[i]);
    }
    for (size_t i = 0; i < COUNT(libs); ++i) {
        Library *lib = &libs[i];
        if (lib->strong || lib->weak)
            printf("summary\t%s\t%u required\t%u weak\t%u unresolved\t%u in overlay%s\n", lib->name, lib->strong,
                   lib->weak, lib->unavailable, lib->alternate, lib->attempted && !lib->handle ? " (library unavailable)" : "");
    }
    if (resolve_all) {
        for (size_t i = 1; i <= ordinal; ++i) {
            Library *lib = &dynamic_libs[i];
            if (lib->strong || lib->weak)
                printf("summary\t%s\t%u required\t%u weak\t%u unresolved\t%u in overlay%s\n", lib->name, lib->strong,
                       lib->weak, lib->unavailable, lib->alternate, lib->attempted && !lib->handle ? " (library unavailable)" : "");
        }
    }
    return 0;
}
