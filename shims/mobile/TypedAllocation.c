// Typed allocation entry points (iOS 17+) on iOS 16.
//
// Code built with newer toolchains, Apple's own frameworks in particular, allocates through
// malloc_type_* and the C++ operator new/delete overloads that take a std::__type_descriptor_t.
// The type information only steers the allocator's isolation policy; without it the classic
// allocator is the exact equivalent, so each entry point forwards to its untyped form.
#include <malloc/malloc.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned long long malloc_type_id_t;
#define EXPORT __attribute__((visibility("default")))

EXPORT void *malloc_type_malloc(size_t size, malloc_type_id_t t) { (void)t; return malloc(size); }
EXPORT void *malloc_type_calloc(size_t count, size_t size, malloc_type_id_t t) { (void)t; return calloc(count, size); }
EXPORT void *malloc_type_realloc(void *p, size_t size, malloc_type_id_t t) { (void)t; return realloc(p, size); }
EXPORT void malloc_type_free(void *p, malloc_type_id_t t) { (void)t; free(p); }
EXPORT void *malloc_type_valloc(size_t size, malloc_type_id_t t) { (void)t; return valloc(size); }
EXPORT void *malloc_type_aligned_alloc(size_t align, size_t size, malloc_type_id_t t) {
    (void)t;
    return aligned_alloc(align, size);
}
EXPORT int malloc_type_posix_memalign(void **out, size_t align, size_t size, malloc_type_id_t t) {
    (void)t;
    return posix_memalign(out, align, size);
}
EXPORT void *malloc_type_zone_malloc(malloc_zone_t *z, size_t size, malloc_type_id_t t) {
    (void)t;
    return malloc_zone_malloc(z ? z : malloc_default_zone(), size);
}
EXPORT void *malloc_type_zone_calloc(malloc_zone_t *z, size_t count, size_t size, malloc_type_id_t t) {
    (void)t;
    return malloc_zone_calloc(z ? z : malloc_default_zone(), count, size);
}
EXPORT void malloc_type_zone_free(malloc_zone_t *z, void *p, malloc_type_id_t t) {
    (void)t;
    malloc_zone_free(z ? z : malloc_default_zone(), p);
}
EXPORT void *malloc_type_zone_realloc(malloc_zone_t *z, void *p, size_t size, malloc_type_id_t t) {
    (void)t;
    return malloc_zone_realloc(z ? z : malloc_default_zone(), p, size);
}
EXPORT void *malloc_type_zone_memalign(malloc_zone_t *z, size_t align, size_t size, malloc_type_id_t t) {
    (void)t;
    return malloc_zone_memalign(z ? z : malloc_default_zone(), align, size);
}
EXPORT void *malloc_type_zone_valloc(malloc_zone_t *z, size_t size, malloc_type_id_t t) {
    (void)t;
    return malloc_zone_valloc(z ? z : malloc_default_zone(), size);
}

// malloc_zone_malloc_with_options (iOS 18): option bit 0 asks for zeroed memory.
static void *with_options(malloc_zone_t *z, size_t align, size_t size, uint64_t options) {
    if (!z) z = malloc_default_zone();
    void *p = align > 16 ? malloc_zone_memalign(z, align, size) : malloc_zone_malloc(z, size);
    if (p && (options & 1)) memset(p, 0, size);
    return p;
}
EXPORT void *malloc_type_zone_malloc_with_options(malloc_zone_t *z, size_t align, size_t size,
                                                  malloc_type_id_t t, uint64_t options) {
    (void)t;
    return with_options(z, align, size, options);
}
EXPORT void *malloc_type_zone_malloc_with_options_internal(malloc_zone_t *z, size_t align, size_t size,
                                                           malloc_type_id_t t, uint64_t options) {
    (void)t;
    return with_options(z, align, size, options);
}

// C++ typed operator new/delete -> the classic overloads in libc++abi.
#define CXX(ret, mangled, params, call) \
    EXPORT ret typed_##mangled params __asm__("__" #mangled); \
    EXPORT ret typed_##mangled params { return call; }
#define CXXV(mangled, params, call) \
    EXPORT void typed_##mangled params __asm__("__" #mangled); \
    EXPORT void typed_##mangled params { call; }

extern void *op_new(size_t) __asm__("__Znwm");
extern void *op_new_nt(size_t, const void *) __asm__("__ZnwmRKSt9nothrow_t");
extern void *op_new_al(size_t, size_t) __asm__("__ZnwmSt11align_val_t");
extern void *op_new_al_nt(size_t, size_t, const void *) __asm__("__ZnwmSt11align_val_tRKSt9nothrow_t");
extern void *op_newa(size_t) __asm__("__Znam");
extern void *op_newa_nt(size_t, const void *) __asm__("__ZnamRKSt9nothrow_t");
extern void *op_newa_al(size_t, size_t) __asm__("__ZnamSt11align_val_t");
extern void *op_newa_al_nt(size_t, size_t, const void *) __asm__("__ZnamSt11align_val_tRKSt9nothrow_t");
extern void op_del(void *) __asm__("__ZdlPv");
extern void op_del_nt(void *, const void *) __asm__("__ZdlPvRKSt9nothrow_t");
extern void op_del_al(void *, size_t) __asm__("__ZdlPvSt11align_val_t");
extern void op_del_al_nt(void *, size_t, const void *) __asm__("__ZdlPvSt11align_val_tRKSt9nothrow_t");
extern void op_del_sz(void *, size_t) __asm__("__ZdlPvm");
extern void op_del_sz_al(void *, size_t, size_t) __asm__("__ZdlPvmSt11align_val_t");
extern void op_dela(void *) __asm__("__ZdaPv");
extern void op_dela_nt(void *, const void *) __asm__("__ZdaPvRKSt9nothrow_t");
extern void op_dela_al(void *, size_t) __asm__("__ZdaPvSt11align_val_t");
extern void op_dela_al_nt(void *, size_t, const void *) __asm__("__ZdaPvSt11align_val_tRKSt9nothrow_t");
extern void op_dela_sz(void *, size_t) __asm__("__ZdaPvm");
extern void op_dela_sz_al(void *, size_t, size_t) __asm__("__ZdaPvmSt11align_val_t");

typedef uint64_t td_t;   // std::__type_descriptor_t (a 64-bit enumeration)

CXX(void *, ZnwmSt19__type_descriptor_t, (size_t n, td_t t), op_new(n))
CXX(void *, ZnwmSt19__type_descriptor_tRKSt9nothrow_t, (size_t n, td_t t, const void *nt), op_new_nt(n, nt))
CXX(void *, ZnwmSt19__type_descriptor_tSt11align_val_t, (size_t n, td_t t, size_t a), op_new_al(n, a))
CXX(void *, ZnwmSt19__type_descriptor_tSt11align_val_tRKSt9nothrow_t, (size_t n, td_t t, size_t a, const void *nt),
    op_new_al_nt(n, a, nt))
CXX(void *, ZnamSt19__type_descriptor_t, (size_t n, td_t t), op_newa(n))
CXX(void *, ZnamSt19__type_descriptor_tRKSt9nothrow_t, (size_t n, td_t t, const void *nt), op_newa_nt(n, nt))
CXX(void *, ZnamSt19__type_descriptor_tSt11align_val_t, (size_t n, td_t t, size_t a), op_newa_al(n, a))
CXX(void *, ZnamSt19__type_descriptor_tSt11align_val_tRKSt9nothrow_t, (size_t n, td_t t, size_t a, const void *nt),
    op_newa_al_nt(n, a, nt))
CXXV(ZdlPvSt19__type_descriptor_t, (void *p, td_t t), op_del(p))
CXXV(ZdlPvSt19__type_descriptor_tRKSt9nothrow_t, (void *p, td_t t, const void *nt), op_del_nt(p, nt))
CXXV(ZdlPvSt19__type_descriptor_tSt11align_val_t, (void *p, td_t t, size_t a), op_del_al(p, a))
CXXV(ZdlPvSt19__type_descriptor_tSt11align_val_tRKSt9nothrow_t, (void *p, td_t t, size_t a, const void *nt),
     op_del_al_nt(p, a, nt))
CXXV(ZdlPvSt19__type_descriptor_tm, (void *p, td_t t, size_t n), op_del_sz(p, n))
CXXV(ZdlPvSt19__type_descriptor_tmSt11align_val_t, (void *p, td_t t, size_t n, size_t a), op_del_sz_al(p, n, a))
CXXV(ZdaPvSt19__type_descriptor_t, (void *p, td_t t), op_dela(p))
CXXV(ZdaPvSt19__type_descriptor_tRKSt9nothrow_t, (void *p, td_t t, const void *nt), op_dela_nt(p, nt))
CXXV(ZdaPvSt19__type_descriptor_tSt11align_val_t, (void *p, td_t t, size_t a), op_dela_al(p, a))
CXXV(ZdaPvSt19__type_descriptor_tSt11align_val_tRKSt9nothrow_t, (void *p, td_t t, size_t a, const void *nt),
     op_dela_al_nt(p, a, nt))
CXXV(ZdaPvSt19__type_descriptor_tm, (void *p, td_t t, size_t n), op_dela_sz(p, n))
CXXV(ZdaPvSt19__type_descriptor_tmSt11align_val_t, (void *p, td_t t, size_t n, size_t a), op_dela_sz_al(p, n, a))
