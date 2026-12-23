// Exercise Swift 6 layout witnesses in a standalone arm64 developer process.
// The layout format follows BytecodeLayouts.cpp from swift-6.4.2.
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "Failed: %s\n", #expr); return 1; } } while (0)
typedef unsigned (*ReadTag)(const void *, const void *);
typedef void (*WriteTag)(void *, unsigned, const void *);
typedef void *(*Take)(void *, void *, const void *);
static unsigned customTag(const uint8_t *p) { return p[1] + 7; }

// Two header words and an operation word precede the enum operands.
static uintptr_t layout[7];
static const uint32_t descriptor[8] = {18 | (1u << 20)}; // enum, HasLayoutString
static struct {
    const uintptr_t *layout;
    const void *witnesses;
    uintptr_t kind;
    const uint32_t *descriptor;
} metadata = {layout, NULL, 0x201, descriptor};

typedef struct { const void *value; uintptr_t state; } Response;
typedef __attribute__((swiftcall)) Response (*Accessor)(uintptr_t, const void *);
typedef __attribute__((swiftcall)) const void *(*Instantiate)(const void *, const void *const *, size_t);
typedef __attribute__((swiftcall)) _Bool (*Subclass)(const void *, const void *);

static int checkReflection(void *lib, void *core, const void *integer) {
    Instantiate instantiate = dlsym(lib, "_swift_instantiateCheckedGenericMetadata");
    Subclass subclass = dlsym(lib, "_swift_class_isSubclass");
    Accessor array = dlsym(core, "$sSaMa");
    const void *arrayDescriptor = dlsym(core, "$sSaMn");
    const void *intDescriptor = dlsym(core, "$sSiMn");
    const void *dictDescriptor = dlsym(core, "$sSDMn");
    CHECK(instantiate && subclass && array && arrayDescriptor && intDescriptor && dictDescriptor);
    const void *args[] = {integer, integer};
    const void *result = instantiate(arrayDescriptor, args, 1);
    CHECK(result && result == array(0, integer).value);
    CHECK(!instantiate(intDescriptor, args, 1));
    CHECK(!instantiate(arrayDescriptor, args, 2));
    CHECK(!instantiate(dictDescriptor, args, 2)); // requires a Hashable witness
    args[0] = NULL;
    CHECK(!instantiate(arrayDescriptor, args, 1));

    const void *(*wrap)(const void *) = dlsym(core, "swift_getObjCClassMetadata");
    const void *(*lookup)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
    CHECK(wrap && lookup);
    const void *base = wrap(lookup("NSArray"));
    const void *derived = wrap(lookup("NSMutableArray"));
    const void *other = wrap(lookup("NSString"));
    CHECK(base && derived && other);
    CHECK(subclass(derived, base) && subclass(base, base));
    CHECK(!subclass(base, derived) && !subclass(other, base));
    puts("Swift reflection: Array<Int>, rejection controls and class hierarchy passed");
    return 0;
}

int main(void) {
    void *lib = dlopen("@loader_path/EncoreModern16.dylib", RTLD_LAZY | RTLD_LOCAL | RTLD_FIRST);
    if (!lib) { fprintf(stderr, "%s\n", dlerror()); return 1; }
    ReadTag read = dlsym(lib, "swift_cvw_multiPayloadEnumGeneric_getEnumTag");
    WriteTag inject = dlsym(lib, "swift_cvw_multiPayloadEnumGeneric_destructiveInjectEnumTag");
    ReadTag custom = dlsym(lib, "swift_cvw_enumFn_getEnumTag");
    Take take = dlsym(lib, "swift_cvw_initWithTake");
    CHECK(read && inject && custom && take);
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_NOW | RTLD_FIRST);
    CHECK(core);
    const void *const *integer = dlsym(core, "$sSiN");
    CHECK(integer);
    CHECK(checkReflection(lib, core, integer) == 0);
    uint64_t src = 0x123456789abcdef0ULL, dest = 0;
    CHECK(take(&dest, &src, integer) == &dest && dest == src);
    metadata.witnesses = integer[-1];
    const void *type = &metadata.kind;
    for (unsigned width = 1; width <= 8; width *= 2) {
        layout[3] = 1; // tag bytes
        layout[4] = 2; // payload cases
        layout[5] = 1024; // empty cases
        layout[6] = width + 1;
        for (unsigned tag = 0; tag < 1026; ++tag) {
            uint8_t value[10];
            memset(value, 0x55, sizeof value);
            inject(value, tag, type);
            CHECK(read(value, type) == tag);
            CHECK(value[width + 1] == 0x55);
            if (tag < 2) CHECK(value[0] == 0x55 && value[width] == tag);
        }
    }
    intptr_t offset = (intptr_t)&customTag - (intptr_t)&layout[3];
    CHECK(offset == (int32_t)offset);
    layout[3] = (uintptr_t)offset;
    uint8_t sample[] = {1, 35};
    CHECK(custom(sample, type) == 42);
    puts("Swift layout witnesses: integer take, 4104 enum round trips and custom tag passed");
    return 0;
}
