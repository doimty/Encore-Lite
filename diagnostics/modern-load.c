// Diagnostic: dlopen EncoreModern libraries on iOS 16 and exercise them.
//   encore-modern-load <dylib> [ag]
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <stdio.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "hc")) {
            typedef struct { void *meta; long state; } resp;
            resp (*ma)(long, void *, void *) = dlsym(RTLD_DEFAULT, "$s7SwiftUI19UIHostingControllerCMa");
            void *empty = dlsym(RTLD_DEFAULT, "$s7SwiftUI9EmptyViewVN");
            void *wt = dlsym(RTLD_DEFAULT, "$s7SwiftUI9EmptyViewVAA0D0AAWP");
            printf("Ma=%p EmptyView=%p witness=%p\n", ma, empty, wt);
            if (!ma || !empty || !wt) continue;
            resp r = ma(0, empty, wt);
            printf("metadata=%p state=%ld\n", r.meta, r.state);
            Dl_info di;
            if (r.meta && dladdr(r.meta, &di)) printf("  metadata in %s (%s)\n", di.dli_fname, di.dli_sname ? di.dli_sname : "?");
            if (dladdr(ma, &di)) printf("  Ma in %s\n", di.dli_fname);
            void *(*allocz)(void *, void *) = dlsym(RTLD_DEFAULT, "objc_allocWithZone");
            const char *(*cname)(void *) = dlsym(RTLD_DEFAULT, "class_getName");
            unsigned long (*isz)(void *) = dlsym(RTLD_DEFAULT, "class_getInstanceSize");
            void *(*super_)(void *) = dlsym(RTLD_DEFAULT, "class_getSuperclass");
            if (r.meta) {
                printf("class name=%s size=%lu super=%p\n", cname(r.meta), isz(r.meta), super_(r.meta));
                void *obj = allocz(r.meta, 0);
                printf("objc_allocWithZone -> %p\n", obj);
            }
            continue;
        }
        if (!strncmp(argv[i], "protos:", 7)) {   // protos:<class>  adopted protocols, their parents, images
            void *(*getc)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
            void **(*adopted)(void *, unsigned *) = dlsym(RTLD_DEFAULT, "class_copyProtocolList");
            void **(*parents)(void *, unsigned *) = dlsym(RTLD_DEFAULT, "protocol_copyProtocolList");
            const char *(*pname)(void *) = dlsym(RTLD_DEFAULT, "protocol_getName");
            void *(*getp)(const char *) = dlsym(RTLD_DEFAULT, "objc_getProtocol");
            signed char (*conforms)(void *, void *) = dlsym(RTLD_DEFAULT, "class_conformsToProtocol");
            void *cls = getc(argv[i] + 7);
            unsigned n = 0, m = 0;
            void **list = cls ? adopted(cls, &n) : 0;
            Dl_info di;
            printf("%s=%p (%s) protocols=%u\n", argv[i] + 7, cls, cls && dladdr(cls, &di) ? di.dli_fname : "?", n);
            for (unsigned k = 0; k < n; k++) {
                void **up = parents(list[k], &m);
                void *canon = getp(pname(list[k]));
                printf("  %s %p canonical=%p (%s) parents=%u:", pname(list[k]), list[k], canon,
                       canon && dladdr(canon, &di) ? di.dli_fname : "?", m);
                for (unsigned q = 0; q < m; q++) printf(" %s", pname(up[q]));
                printf("\n");
            }
            void *scene = getp("UISceneDelegate");
            printf("  class_conformsToProtocol(UISceneDelegate=%p)=%d\n", scene, scene && cls ? conforms(cls, scene) : 0);
            continue;
        }
        if (!strncmp(argv[i], "nosel:", 6)) {   // nosel:<file>  selectors no class or metaclass implements
            int (*list)(void **, int) = dlsym(RTLD_DEFAULT, "objc_getClassList");
            void **(*methods)(void *, unsigned *) = dlsym(RTLD_DEFAULT, "class_copyMethodList");
            void *(*isa)(void *) = dlsym(RTLD_DEFAULT, "object_getClass");
            const char *(*selname)(void *) = dlsym(RTLD_DEFAULT, "sel_getName");
            void *(*method_sel)(void *) = dlsym(RTLD_DEFAULT, "method_getName");
            void *(*registered)(const char *) = dlsym(RTLD_DEFAULT, "sel_registerName");
            int n = list(NULL, 0);
            void **classes = malloc(n * sizeof *classes);
            n = list(classes, n);
            // open-addressing set of implemented SEL pointers
            size_t cap = 1 << 22;
            void **set = calloc(cap, sizeof *set);
            for (int c = 0; c < n; c++) {
                for (int meta = 0; meta < 2; meta++) {
                    unsigned m = 0;
                    void **ml = methods(meta ? isa(classes[c]) : classes[c], &m);
                    for (unsigned k = 0; k < m; k++) {
                        void *sel = method_sel(ml[k]);
                        size_t h = ((uintptr_t)sel >> 3) & (cap - 1);
                        while (set[h] && set[h] != sel) h = (h + 1) & (cap - 1);
                        set[h] = sel;
                    }
                    free(ml);
                }
            }
            FILE *f = fopen(argv[i] + 6, "r");
            char line[1024];
            while (f && fgets(line, sizeof line, f)) {
                line[strcspn(line, "\n")] = 0;
                void *sel = registered(line);
                size_t h = ((uintptr_t)sel >> 3) & (cap - 1);
                while (set[h] && set[h] != sel) h = (h + 1) & (cap - 1);
                if (!set[h]) printf("nosel %s\n", selname(sel));
            }
            continue;
        }
        if (!strncmp(argv[i], "img:", 4)) {   // img:<Class>  class_getImageName / dladdr / bundleForClass
            void *(*getc)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
            const char *(*imgname)(void *) = dlsym(RTLD_DEFAULT, "class_getImageName");
            void *cls = getc(argv[i] + 4);
            Dl_info di;
            printf("%s=%p class_getImageName=%s dladdr=%s\n", argv[i] + 4, cls, cls ? (imgname(cls) ?: "(null)") : "-",
                   cls && dladdr(cls, &di) ? di.dli_fname : "(none)");
            if (cls) {
                // objc_msgSend must be called through the exact (non-variadic) signature on arm64.
                void *(*msg0)(void *, void *) = dlsym(RTLD_DEFAULT, "objc_msgSend");
                void *(*msg1)(void *, void *, void *) = dlsym(RTLD_DEFAULT, "objc_msgSend");
                void *(*sel)(const char *) = dlsym(RTLD_DEFAULT, "sel_registerName");
                void *bundleClass = getc("NSBundle");
                void *b = msg1(bundleClass, sel("bundleForClass:"), cls);
                void *path = b ? msg0(b, sel("bundlePath")) : 0;
                printf("  bundleForClass: %s\n", path ? (const char *)msg0(path, sel("UTF8String")) : "(nil)");
            }
            continue;
        }
        if (!strncmp(argv[i], "ro:", 3)) {   // ro:<image substring>:<class name>  raw class_ro_t method lists
            char want[512]; strncpy(want, argv[i] + 3, sizeof want - 1); want[sizeof want - 1] = 0;
            char *cname = strchr(want, ':'); if (!cname) continue; *cname++ = 0;
            for (uint32_t k = 0; k < _dyld_image_count(); k++) {
                if (!strstr(_dyld_get_image_name(k), want)) continue;
                const struct mach_header_64 *mh = (const void *)_dyld_get_image_header(k);
                unsigned long size = 0;
                uintptr_t *cl = (uintptr_t *)getsectiondata(mh, "__DATA_CONST", "__objc_classlist", &size);
                for (unsigned long c = 0; cl && c < size / 8; c++) {
                    uintptr_t cls = cl[c];
                    for (int meta = 0; meta < 2; meta++) {
                        uintptr_t ro = ((uintptr_t *)cls)[4] & 0x00007ffffffffff8UL;
                        const char *nm = *(const char **)(ro + 0x18);
                        if (strcmp(nm, cname)) break;
                        uintptr_t ml = *(uintptr_t *)(ro + 0x20);
                        printf("%s cls=%#lx ro=%#lx flags=%#x methods=%#lx\n", meta ? "meta" : "class", cls, ro, *(uint32_t *)ro, ml);
                        for (uintptr_t sc = ((uintptr_t *)cls)[1]; sc; sc = ((uintptr_t *)sc)[1]) {
                            Dl_info sdi; uintptr_t sbits = ((uintptr_t *)sc)[4] & 0x00007ffffffffff8UL;
                            bool realized = (*(uint32_t *)sbits & 0x80000000) != 0;   // RW_REALIZED
                            const char *sn = realized ? "(realized)" : *(const char **)(sbits + 0x18);
                            printf("  super %#lx %s in %s ro.methods=%#lx\n", sc, sn, dladdr((void *)sc, &sdi) ? sdi.dli_fname : "??",
                                   realized ? 0 : *(uintptr_t *)(sbits + 0x20));
                        }
                        if (ml && !(ml & 1)) {
                            uint32_t es = ((uint32_t *)ml)[0], cnt = ((uint32_t *)ml)[1];
                            printf("  es=%#x count=%u\n", es, cnt);
                            for (uint32_t m = 0; m < cnt && (es & 0x80000000); m++) {
                                int32_t *e = (int32_t *)(ml + 8 + (es & 0xfffc) * m);
                                const char **slot = (const char **)((char *)e + e[0]);
                                Dl_info di; const char *where = dladdr(slot, &di) ? di.dli_fname : "?";
                                printf("  [%u] slot=%p (%s) *slot=%p", m, (void *)slot, where, (void *)*slot);
                                if (dladdr(*slot, &di)) printf(" -> %.60s", *slot);
                                printf("\n");
                            }
                        }
                        for (uint32_t q = 0; q < _dyld_image_count(); q++) {
                            const struct mach_header_64 *qh = (const void *)_dyld_get_image_header(q);
                            const char *segs[] = {"__DATA_CONST", "__DATA", "__DATA_DIRTY"};
                            for (int sg = 0; sg < 3; sg++) {
                                unsigned long csz = 0;
                                uintptr_t *cats = (uintptr_t *)getsectiondata(qh, segs[sg], "__objc_catlist", &csz);
                                for (unsigned long z = 0; cats && z < csz / 8; z++) {
                                    uintptr_t *cat = (uintptr_t *)cats[z];
                                    if (cat[1] != cls && !(meta == 0 && cat[1] == cls)) continue;
                                    printf("  category %s in %s (%s): inst=%#lx class=%#lx\n", (const char *)cat[0],
                                           _dyld_get_image_name(q), segs[sg], cat[2], cat[3]);
                                    for (int w = 2; w < 4; w++) {
                                        uintptr_t l = cat[w];
                                        if (!l) continue;
                                        uint32_t es = ((uint32_t *)l)[0], cnt = ((uint32_t *)l)[1];
                                        printf("    list %#lx es=%#x count=%u\n", l, es, cnt);
                                        for (uint32_t m = 0; m < cnt && m < 4 && (es & 0x80000000); m++) {
                                            int32_t *e = (int32_t *)(l + 8 + (es & 0xfffc) * m);
                                            const char **slot = (const char **)((char *)e + e[0]);
                                            printf("     [%u] slot=%p *slot=%p\n", m, (void *)slot, (void *)*slot);
                                        }
                                    }
                                }
                            }
                        }
                        cls = ((uintptr_t *)cls)[0];   // metaclass
                    }
                }
            }
            continue;
        }
        if (!strncmp(argv[i], "realize:", 8)) {   // realize:<image path>  realize every class and metaclass
            const char **(*names)(const char *, unsigned *) = dlsym(RTLD_DEFAULT, "objc_copyClassNamesForImage");
            void *(*getc)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
            void *(*isa)(void *) = dlsym(RTLD_DEFAULT, "object_getClass");
            void **(*copym)(void *, unsigned *) = dlsym(RTLD_DEFAULT, "class_copyMethodList");
            unsigned n = 0;
            const char **list = names(argv[i] + 8, &n);
            printf("%u classes\n", n);
            for (unsigned k = 0; k < n; k++) {
                fprintf(stderr, "realize %s\n", list[k]);
                void *cls = getc(list[k]);
                unsigned m = 0, mm = 0;
                if (cls) { copym(cls, &m); copym(isa(cls), &mm); }
            }
            printf("realized %u classes\n", n);
            continue;
        }
        if (!strncmp(argv[i], "name:", 5)) {
            const void *(*byname)(const char *, size_t, const void *, const void *const *) =
                dlsym(RTLD_DEFAULT, "swift_getTypeByMangledNameInContext");
            const void *(*byname2)(const char *, size_t, const void *, const void *const *) =
                dlsym(RTLD_DEFAULT, "swift_getTypeByMangledNameInContext2");
            const char *n = argv[i] + 5;
            const void *m = byname(n, strlen(n), 0, 0);
            Dl_info di;
            printf("%s -> %p %s\n", n, m, m && dladdr(m, &di) ? di.dli_fname : "");
            if (byname2) { m = byname2(n, strlen(n), 0, 0); printf("  (2) -> %p\n", m); }
            continue;
        }
        if (!strncmp(argv[i], "cmeth:", 6)) {      // cmeth:Class:selector  (class method)
            char cls[128], sel[256];
            if (sscanf(argv[i] + 6, "%127[^:]:%255s", cls, sel) == 2) {
                void *(*getClass)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
                void *(*selReg)(const char *) = dlsym(RTLD_DEFAULT, "sel_registerName");
                void *(*classMethod)(void *, void *) = dlsym(RTLD_DEFAULT, "class_getClassMethod");
                void *(*instMethod)(void *, void *) = dlsym(RTLD_DEFAULT, "class_getInstanceMethod");
                void *(*imp)(void *) = dlsym(RTLD_DEFAULT, "method_getImplementation");
                void *c = getClass(cls), *s = selReg(sel);
                void *m = c ? classMethod(c, s) : 0, *im = c ? instMethod(c, s) : 0;
                Dl_info di;
                void *f = m ? imp(m) : 0;
                printf("%s %s: class method %p imp %p (%s)  instance method %p\n", cls, sel, m, f,
                       f && dladdr(f, &di) ? di.dli_fname : "-", im);
            }
            continue;
        }
        if (!strncmp(argv[i], "mlist:", 6)) {     // mlist:[+]Class  methods whose name contains "swiftUI"/"swiftui"
            const char *n = argv[i] + 6; int meta = *n == '+'; if (meta) n++;
            void *(*getClass)(const char *) = dlsym(RTLD_DEFAULT, "objc_getClass");
            void *(*objGetClass)(void *) = dlsym(RTLD_DEFAULT, "object_getClass");
            void **(*copyML)(void *, unsigned *) = dlsym(RTLD_DEFAULT, "class_copyMethodList");
            void *(*mname)(void *) = dlsym(RTLD_DEFAULT, "method_getName");
            void *(*mimp)(void *) = dlsym(RTLD_DEFAULT, "method_getImplementation");
            const char *(*selname)(void *) = dlsym(RTLD_DEFAULT, "sel_getName");
            void *(*selReg)(const char *) = dlsym(RTLD_DEFAULT, "sel_registerName");
            void *c = getClass(n); if (meta && c) c = objGetClass(c);
            unsigned cnt = 0; void **ms = c ? copyML(c, &cnt) : 0;
            printf("%s%s: %u methods\n", meta ? "+" : "-", n, cnt);
            for (unsigned k = 0; k < cnt; k++) {
                const char *sn = selname(mname(ms[k]));
                if (strstr(sn, "wiftUI") || strstr(sn, "wiftui")) {
                    Dl_info di; void *f = mimp(ms[k]);
                    printf("  %s sel=%p registered=%p imp=%s\n", sn, mname(ms[k]), selReg(sn), dladdr(f, &di) ? di.dli_fname : "?");
                }
            }
            continue;
        }
        if (!strncmp(argv[i], "cats:", 5)) {
            const char *want = argv[i] + 5;
            const char *(*cname)(void *) = dlsym(RTLD_DEFAULT, "class_getName");
            for (uint32_t k = 0; k < _dyld_image_count(); k++) {
                if (!strstr(_dyld_get_image_name(k), want)) continue;
                const struct mach_header_64 *mh = (const void *)_dyld_get_image_header(k);
                const char *segs[] = {"__DATA", "__DATA_CONST", "__DATA_DIRTY"};
                for (int sgi = 0; sgi < 3; sgi++) {
                    unsigned long size = 0;
                    void **cl = (void **)getsectiondata(mh, segs[sgi], "__objc_catlist", &size);
                    unsigned long isz = 0; void *ii = getsectiondata(mh, segs[sgi], "__objc_imageinfo", &isz);
                    printf("%s %s: catlist=%p n=%lu imageinfo=%p\n", want, segs[sgi], cl, size / 8, ii);
                    if (ii) printf("  imageinfo flags=%#x\n", ((uint32_t *)ii)[1]);
                    for (unsigned long j = 0; cl && j < size / 8; j++) {
                        void **cat = cl[j];
                        if (1)
                            printf("  [%lu] cat=%p name=%s cls=%p (%s) inst=%p cls=%p\n", j, cat, cat ? (char *)cat[0] : "?",
                                   cat ? cat[1] : 0, cat && cat[1] ? cname(cat[1]) : "-", cat ? cat[2] : 0, cat ? cat[3] : 0);
                    }
                }
            }
            continue;
        }
        if (!strncmp(argv[i], "tlv:", 4)) {
            const char *want = argv[i] + 4;
            for (uint32_t k = 0; k < _dyld_image_count(); k++) {
                if (!strstr(_dyld_get_image_name(k), want)) continue;
                const struct mach_header_64 *mh = (const void *)_dyld_get_image_header(k);
                unsigned long size = 0;
                uint8_t *tv = getsectiondata(mh, "__AUTH", "__thread_vars", &size);
                if (!tv) tv = getsectiondata(mh, "__DATA", "__thread_vars", &size);
                printf("%s mh=%p flags=%#x thread_vars=%p size=%lu\n", want, mh, mh->flags, tv, size);
                unsigned long ts = 0; uint8_t *td = getsectiondata(mh, "__AUTH", "__thread_bss", &ts);
                printf("  thread_bss=%p size=%lu\n", td, ts);
                Dl_info di;
                for (unsigned long j = 0; tv && j < size / 24 && j < 6; j++) {
                    void **d = (void **)(tv + 24 * j);
                    printf("  [%lu] thunk=%p (%s) key=%p offset=%p\n", j, d[0], d[0] && dladdr(d[0], &di) && di.dli_sname ? di.dli_sname : "?", d[1], d[2]);
                }
                if (tv && size >= 24) {
                    void *(*thunk)(void *) = *(void **)tv;
                    void *addr = thunk(tv);
                    printf("  thunk(desc0) -> %p\n", addr);
                }
            }
            continue;
        }
        if (!strcmp(argv[i], "ag")) {
            void *(*create)(void) = dlsym(RTLD_DEFAULT, "AGGraphCreate");
            void *(*sub)(void *) = dlsym(RTLD_DEFAULT, "AGSubgraphCreate");
            uint64_t (*counter)(void *, int) = dlsym(RTLD_DEFAULT, "AGGraphGetCounter");
            printf("AGGraphCreate=%p AGSubgraphCreate=%p AGGraphGetCounter=%p\n", create, sub, counter);
            if (create) {
                void *g = create();
                printf("graph=%p\n", g);
                if (sub && g) printf("subgraph=%p\n", sub(g));
                if (counter && g) for (int k = 0; k < 6; k++) printf("counter[%d]=%llu\n", k, (unsigned long long)counter(g, k));
            }
            continue;
        }
        void *h = dlopen(argv[i], RTLD_LAZY | RTLD_GLOBAL);
        printf("dlopen %s -> %p %s\n", argv[i], h, h ? "" : dlerror());
    }
    return 0;
}
