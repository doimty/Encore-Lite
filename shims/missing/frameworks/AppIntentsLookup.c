// Apps name ResolverSpecificationBuilder<P>.Specification<P, each R> in type
// strings that use parameter-pack mangling, which iOS 16's demangler rejects
// (associated and opaque types of a `resolvers` getter). Answer those with the
// stand-in type. This overrides the weak encore_resolve_type_name hook in
// shims/runtime/compat.c; a build that links scripts/modern/swiftrt's lookup.cpp
// already has the hook and must leave this file out.
#include <stddef.h>
#include <stdint.h>
#include <string.h>

typedef struct { uintptr_t word[4]; } encore_type_lookup;   // TypeLookupErrorOr<TypeInfo>
typedef struct { const void *metadata; size_t state; } encore_metadata_response;

extern const char encoreSpecificationDescriptor __asm__("_$s10AppIntents28ResolverSpecificationBuilderO0D0VMn");
extern __attribute__((swiftcall)) encore_metadata_response encoreSpecificationMetadata(size_t request)
    __asm__("_$s10AppIntents28ResolverSpecificationBuilderO0D0VMa");

__attribute__((visibility("hidden")))
int encore_resolve_type_name(size_t request, const char *name, size_t len, const void *const *args,
                             const void *substitution, encore_type_lookup *result) {
    // A symbolic reference to the descriptor, its generic arguments, "G".
    if (!name || len < 7 || (name[0] != 1 && name[0] != 2) || name[5] != 'y' || name[len - 1] != 'G') return 0;
    int32_t offset;
    memcpy(&offset, name + 1, sizeof offset);
    const void *target = name + 1 + offset;
    if (name[0] == 2) target = *(const void *const *)target;
    if (target != (const void *)&encoreSpecificationDescriptor) return 0;
    *result = (encore_type_lookup){{(uintptr_t)encoreSpecificationMetadata(request).metadata, 0, 0, 0}};
    return 1;
}
