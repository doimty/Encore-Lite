/*
 * crashsnap: when the process takes SIGSEGV or SIGBUS, write the faulting thread's
 * registers, the memory behind x19..x23, the stack, and the last calls recorded by the
 * branch-island trap to /private/var/tmp/crashsnap.txt. Then restore the default action,
 * so the normal crash report is still written.
 *
 * Generic: records the machine state of any crash in this process. Memory is read with
 * mach_vm_read_overwrite, so an unreadable address is reported instead of faulting again.
 */
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

#define SNAP_PATH "/private/var/tmp/crashsnap.txt"
#define SNAP_WORDS 48

/* SwiftUI's unslid __TEXT base in the iOS 16.7.16 cache (build 20H392). All images in
 * the shared cache share one slide, so the slide is SwiftUI's live base minus this. */
#define SWIFTUI_UNSLID 0x18a498000ULL

/* Branch island that the crash path calls. It jumps to swift_getAssociatedTypeWitness. */
#define ISLAND_UNSLID 0x18dbdb438ULL
#define ATW_UNSLID 0x180fc5fe8ULL
#define TRAP_PAGE 0x4000ULL
#define RING_N 64

struct trap_entry {
    uint64_t lr, x0, x1, x2, x3, x4, wt, conf8;
};
static struct trap_entry g_ring[RING_N];
static volatile uint64_t g_seq = 0;
static volatile uint64_t g_island = 0, g_target = 0;

/* Second trap: the branch island SwiftUI's __swift_instantiateGenericMetadata
 * helper uses to enter _swift_getGenericMetadata. It carries the descriptor (x2)
 * and the array of generic arguments (x1), so recording these calls tells us
 * which SwiftUI generic types the view graph instantiates and with what args. */
#define GMD_ISLAND_UNSLID 0x18dbdb4d4ULL
#define GMD_TARGET_UNSLID 0x180fbd108ULL
#define GMD_N 128
struct gmd_entry {
    uint64_t lr, lr2, req, args, desc, a[6];
    uint64_t bt[6];
};
static struct gmd_entry g_gmd[GMD_N];
static volatile uint64_t g_gseq = 0;
static volatile uint64_t g_gmd_island = 0, g_gmd_target = 0;

/* Third island: swift_getAssociatedConformanceWitness. We redirect it through
 * acw_hook so the returned witness table (and its entries) can be recorded. */
#define ACW_ISLAND_UNSLID 0x18dbdb42cULL
#define ACW_TARGET_UNSLID 0x180fc60c8ULL
#define ACW_N 64
struct acw_entry {
    uint64_t lr, ret, a, b, c, d, e, e20;
    uint64_t w[6];
    uint64_t aw[8], cw[4];
};
static struct acw_entry g_acw[ACW_N];
static volatile uint64_t g_aseq = 0;
static volatile uint64_t g_acw_island = 0;
static uint64_t g_acw_target = 0;

static void snap_dump(int fd, const char *label, uint64_t base) {
    dprintf(fd, "MEM %s @%llx\n", label, (unsigned long long)base);
    if (base < 0x100000) {
        dprintf(fd, "  (not a pointer)\n");
        return;
    }
    uint64_t buf[SNAP_WORDS];
    mach_vm_size_t out = 0;
    kern_return_t kr = mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)base,
                                              sizeof buf, (mach_vm_address_t)buf, &out);
    if (kr != KERN_SUCCESS) {
        dprintf(fd, "  unreadable kr=%d\n", kr);
        return;
    }
    for (int k = 0; k < SNAP_WORDS; k++) {
        dprintf(fd, "  +%02x %016llx\n", k * 8, (unsigned long long)buf[k]);
    }
}

static uint64_t image_header(const char *needle) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, needle)) {
            return (uint64_t)(uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

static void snap_code(int fd, uint64_t unslid, uint64_t slide) {
    uint64_t runtime = unslid + slide;
    dprintf(fd, "CODE unslid %llx runtime %llx\n", (unsigned long long)unslid,
            (unsigned long long)runtime);
    uint32_t words[12];
    mach_vm_size_t out = 0;
    kern_return_t kr = mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)runtime,
                                              sizeof words, (mach_vm_address_t)words, &out);
    if (kr != KERN_SUCCESS) {
        dprintf(fd, "  unreadable kr=%d\n", kr);
        return;
    }
    for (int k = 0; k < 12; k++) {
        dprintf(fd, "  +%02x %08x\n", k * 4, words[k]);
    }
}

static uint64_t safe_read64(uint64_t addr) {
    uint64_t v = 0;
    mach_vm_size_t out = 0;
    if (addr < 0x100000) return ~0ULL;
    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)addr, 8,
                               (mach_vm_address_t)&v, &out) != KERN_SUCCESS) {
        return ~0ULL;
    }
    return v;
}

typedef void *(*acw_fn)(void *, void *, void *, void *, void *);
static void *acw_hook(void *a, void *b, void *c, void *d, void *e) {
    acw_fn orig = (acw_fn)g_acw_target;
    void *r = orig(a, b, c, d, e);
    if (r) {
        uint64_t seq = g_aseq;
        struct acw_entry *en = &g_acw[seq % ACW_N];
        en->lr = (uint64_t)__builtin_return_address(0);
        en->ret = (uint64_t)r;
        en->a = (uint64_t)a;
        en->b = (uint64_t)b;
        en->c = (uint64_t)c;
        en->d = (uint64_t)d;
        en->e = (uint64_t)e;
        en->e20 = safe_read64((uint64_t)r + 0x20);
        for (int k = 0; k < 6; k++) en->w[k] = safe_read64((uint64_t)r + (uint64_t)k * 8);
        for (int k = 0; k < 8; k++) en->aw[k] = safe_read64((uint64_t)a + (uint64_t)k * 8);
        for (int k = 0; k < 4; k++) en->cw[k] = safe_read64((uint64_t)c + (uint64_t)k * 8);
        g_aseq = seq + 1;
    }
    return r;
}

/* Read a context descriptor's name (relative pointer at descriptor+8) and walk up
 * to two parents (relative pointer at +4). Returns 1 if the descriptor looks valid. */
static int desc_label(uint64_t desc, char *buf, size_t len) {
    if (desc < 0x100000 || (desc & 3)) return 0;
    uint32_t flags = 0;
    mach_vm_size_t o = 0;
    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)desc, 4,
                               (mach_vm_address_t)&flags, &o) != KERN_SUCCESS) return 0;
    uint32_t kind = flags & 0x1f;
    if (kind < 0x10 || kind > 0x14) return 0;
    int32_t rel = 0;
    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(desc + 8), 4,
                               (mach_vm_address_t)&rel, &o) != KERN_SUCCESS) return 0;
    char name[160];
    memset(name, 0, sizeof name);
    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(desc + 8 + (int64_t)rel),
                               sizeof name - 1, (mach_vm_address_t)name, &o) != KERN_SUCCESS) return 0;
    for (size_t i = 0; name[i]; i++) if ((unsigned char)name[i] < 32 || (unsigned char)name[i] > 126) return 0;
    snprintf(buf, len, "%s", name);
    uint64_t cur = desc;
    for (int depth = 0; depth < 2; depth++) {
        int32_t prel = 0;
        if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(cur + 4), 4,
                                   (mach_vm_address_t)&prel, &o) != KERN_SUCCESS) break;
        if (!prel) break;
        cur = cur + 4 + (int64_t)prel;
        int32_t nrel = 0;
        if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(cur + 8), 4,
                                   (mach_vm_address_t)&nrel, &o) != KERN_SUCCESS) break;
        char pname[160];
        memset(pname, 0, sizeof pname);
        if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(cur + 8 + (int64_t)nrel),
                                   sizeof pname - 1, (mach_vm_address_t)pname, &o) != KERN_SUCCESS) break;
        char tmp[360];
        snprintf(tmp, sizeof tmp, "%s.%s", pname, buf);
        snprintf(buf, len, "%s", tmp);
    }
    return 1;
}

/* Stack-resident metadata pointers: a metadata pointer starts with a kind word and
 * stores its type descriptor at +8. Scan the first 0x400 bytes of stack for words
 * that look like that, and print the descriptor name of each. */
static void snap_stack_types(int fd, uint64_t sp) {
    uint64_t pairs[128][2];
    mach_vm_size_t out = 0;
    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)sp, sizeof pairs,
                               (mach_vm_address_t)pairs, &out) != KERN_SUCCESS) return;
    for (int i = 0; i < 128; i++) {
        uint64_t m = pairs[i][0];
        if (m < 0x100000 || (m & 7)) continue;
        uint64_t desc = 0;
        if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(m + 8), 8,
                                   (mach_vm_address_t)&desc, &out) != KERN_SUCCESS) continue;
        char label[384];
        if (desc_label(desc, label, sizeof label)) {
            dprintf(fd, "STYPE sp+%03x metadata=%llx desc=%llx name=%s\n", i * 8,
                    (unsigned long long)m, (unsigned long long)desc, label);
        }
    }
}

static void snap_handler(int sig, siginfo_t *si, void *ctx) {
    ucontext_t *uc = (ucontext_t *)ctx;
    struct __darwin_mcontext64 *mc = uc->uc_mcontext;
    int fd = open(SNAP_PATH, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        dprintf(fd, "CSVERSION 4 sig=%d pc=%llx\n", sig, (unsigned long long)mc->__ss.__pc);
        dprintf(fd, "SIG %d addr=%p pc=%llx lr=%llx sp=%llx fp=%llx\n", sig, si->si_addr,
                (unsigned long long)mc->__ss.__pc, (unsigned long long)mc->__ss.__lr,
                (unsigned long long)mc->__ss.__sp, (unsigned long long)mc->__ss.__fp);
        for (int i = 0; i < 29; i++) {
            dprintf(fd, "x%d=%llx%s", i, (unsigned long long)mc->__ss.__x[i],
                    (i % 4 == 3) ? "\n" : " ");
        }
        dprintf(fd, "\n");
        static const int regs[] = {19, 20, 21, 22, 23};
        char label[8];
        for (unsigned r = 0; r < sizeof regs / sizeof regs[0]; r++) {
            snprintf(label, sizeof label, "x%d", regs[r]);
            snap_dump(fd, label, mc->__ss.__x[regs[r]]);
        }
        /* The last calls recorded by the island trap, oldest first. The last entry is
         * the call that was running when the process faulted. */
        uint64_t seq = g_seq;
        uint64_t count = seq < RING_N ? seq : RING_N;
        dprintf(fd, "RING count=%llu seq=%llu\n", (unsigned long long)count,
                (unsigned long long)seq);
        for (uint64_t k = 0; k < count; k++) {
            uint64_t idx = (seq - count + k) % RING_N;
            struct trap_entry *e = &g_ring[idx];
            dprintf(fd, "RCALL k=%llu lr=%llx req=%llx wt=%llx conf=%llx reqBase=%llx assoc=%llx wt0=%llx conf8=%llx\n",
                    (unsigned long long)k, (unsigned long long)e->lr,
                    (unsigned long long)e->x0, (unsigned long long)e->x1,
                    (unsigned long long)e->x2, (unsigned long long)e->x3,
                    (unsigned long long)e->x4, (unsigned long long)e->wt,
                    (unsigned long long)e->conf8);
        }
        /* For the last recorded call: resolve the conformance's protocol name from memory
         * and dump the witness-table entries the call read. */
        if (seq > 0) {
            struct trap_entry *last = &g_ring[(seq - 1) % RING_N];
            uint64_t cdesc = last->wt;
            if (cdesc >= 0x100000 && cdesc != ~0ULL) {
                uint32_t raw = 0;
                mach_vm_size_t o = 0;
                mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)cdesc, 4,
                                       (mach_vm_address_t)&raw, &o);
                int32_t rel = (int32_t)raw;
                uint64_t proto = 0;
                if (rel & 1) {
                    proto = safe_read64(cdesc + (uint64_t)(int64_t)(rel & ~1));
                } else {
                    proto = cdesc + (uint64_t)(int64_t)rel;
                }
                dprintf(fd, "PROTO conformance=%llx rel=%x protocol=%llx\n",
                        (unsigned long long)cdesc, (unsigned)raw, (unsigned long long)proto);
                if (proto >= 0x100000 && proto != ~0ULL) {
                    uint32_t nraw = 0;
                    mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)(proto + 8), 4,
                                           (mach_vm_address_t)&nraw, &o);
                    uint64_t nameaddr = proto + 8 + (uint64_t)(int64_t)(int32_t)nraw;
                    char nbuf[96];
                    memset(nbuf, 0, sizeof nbuf);
                    mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)nameaddr,
                                           sizeof nbuf - 1, (mach_vm_address_t)nbuf, &o);
                    dprintf(fd, "PROTO name=%s\n", nbuf);
                }
                uint64_t wt = last->x1;
                if (wt >= 0x100000 && wt != ~0ULL) {
                    uint64_t wbuf[16];
                    mach_vm_size_t wo = 0;
                    if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)wt, sizeof wbuf,
                                               (mach_vm_address_t)wbuf, &wo) == KERN_SUCCESS) {
                        for (int k = 0; k < 16; k++) {
                            dprintf(fd, "WT[%d] %016llx\n", k, (unsigned long long)wbuf[k]);
                        }
                    }
                }
            }
        }
        /* Last calls through SwiftUI's __swift_instantiateGenericMetadata helper. */
        {
            uint64_t gseq = g_gseq;
            uint64_t gcount = gseq < GMD_N ? gseq : GMD_N;
            dprintf(fd, "GMDRING count=%llu seq=%llu\n", (unsigned long long)gcount,
                    (unsigned long long)gseq);
            for (uint64_t k = 0; k < gcount; k++) {
                uint64_t idx = (gseq - gcount + k) % GMD_N;
                struct gmd_entry *e = &g_gmd[idx];
                char label[384] = "?";
                desc_label(e->desc, label, sizeof label);
                dprintf(fd, "GCALL k=%llu lr=%llx lr2=%llx req=%llx desc=%llx name=%s args=%llx,%llx,%llx,%llx,%llx,%llx\n",
                        (unsigned long long)k, (unsigned long long)e->lr,
                        (unsigned long long)e->lr2,
                        (unsigned long long)e->req, (unsigned long long)e->desc, label,
                        (unsigned long long)e->a[0], (unsigned long long)e->a[1],
                        (unsigned long long)e->a[2], (unsigned long long)e->a[3],
                        (unsigned long long)e->a[4], (unsigned long long)e->a[5]);
                dprintf(fd, "GBT k=%llu bt=%llx,%llx,%llx,%llx,%llx,%llx\n",
                        (unsigned long long)k, (unsigned long long)e->bt[0],
                        (unsigned long long)e->bt[1], (unsigned long long)e->bt[2],
                        (unsigned long long)e->bt[3], (unsigned long long)e->bt[4],
                        (unsigned long long)e->bt[5]);
            }
        }
        /* Associated conformance witness lookups that returned a table. */
        {
            uint64_t aseq = g_aseq;
            uint64_t acount = aseq < ACW_N ? aseq : ACW_N;
            dprintf(fd, "ACWRING count=%llu seq=%llu\n", (unsigned long long)acount,
                    (unsigned long long)aseq);
            for (uint64_t k = 0; k < acount; k++) {
                uint64_t idx = (aseq - acount + k) % ACW_N;
                struct acw_entry *e = &g_acw[idx];
                dprintf(fd, "ACWCALL k=%llu lr=%llx ret=%llx e20=%llx a=%llx b=%llx c=%llx d=%llx e=%llx w=%llx,%llx,%llx,%llx,%llx,%llx\n",
                        (unsigned long long)k, (unsigned long long)e->lr,
                        (unsigned long long)e->ret, (unsigned long long)e->e20,
                        (unsigned long long)e->a, (unsigned long long)e->b,
                        (unsigned long long)e->c, (unsigned long long)e->d,
                        (unsigned long long)e->e, (unsigned long long)e->w[0],
                        (unsigned long long)e->w[1], (unsigned long long)e->w[2],
                        (unsigned long long)e->w[3], (unsigned long long)e->w[4],
                        (unsigned long long)e->w[5]);
                dprintf(fd, "ACWX k=%llu aw=%llx,%llx,%llx,%llx,%llx,%llx,%llx,%llx cw=%llx,%llx,%llx,%llx\n",
                        (unsigned long long)k,
                        (unsigned long long)e->aw[0], (unsigned long long)e->aw[1],
                        (unsigned long long)e->aw[2], (unsigned long long)e->aw[3],
                        (unsigned long long)e->aw[4], (unsigned long long)e->aw[5],
                        (unsigned long long)e->aw[6], (unsigned long long)e->aw[7],
                        (unsigned long long)e->cw[0], (unsigned long long)e->cw[1],
                        (unsigned long long)e->cw[2], (unsigned long long)e->cw[3]);
            }
        }
        /* Stack around the faulting frame. */
        {
            uint64_t sp = mc->__ss.__sp;
            uint64_t words[1024];
            mach_vm_size_t sout = 0;
            dprintf(fd, "STACK from sp %llx\n", (unsigned long long)sp);
            if (mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)sp, sizeof words,
                                       (mach_vm_address_t)words, &sout) == KERN_SUCCESS) {
                for (int k = 0; k < 1024; k++) {
                    dprintf(fd, "  sp+%03x %016llx\n", k * 8, (unsigned long long)words[k]);
                }
            } else {
                dprintf(fd, "  unreadable\n");
            }
        }
        snap_stack_types(fd, mc->__ss.__sp);
        dprintf(fd, "ChatGPT header %llx\n",
                (unsigned long long)image_header("/ChatGPT.framework/ChatGPT"));
        uint64_t swiftui = image_header("/SwiftUI.framework/SwiftUI");
        dprintf(fd, "SwiftUI header %llx\n", (unsigned long long)swiftui);
        if (swiftui) {
            uint64_t slide = swiftui - SWIFTUI_UNSLID;
            dprintf(fd, "cache slide %llx\n", (unsigned long long)slide);
            snap_code(fd, ISLAND_UNSLID, slide);
            snap_code(fd, 0x18a4f40a0ULL, slide);
            snap_code(fd, 0x18a4f4184ULL, slide);
        }
        close(fd);
    }
    signal(sig, SIG_DFL);
}

/* Trap on the branch island the crash path calls. A brk replaces the island's first
 * instruction. The SIGTRAP handler records the call's arguments in a ring buffer, then
 * resumes at the island's br with x16 = the real target, so the original call runs
 * unchanged. */
static void trap_handler(int sig, siginfo_t *si, void *ctx) {
    (void)si;
    ucontext_t *uc = (ucontext_t *)ctx;
    struct __darwin_mcontext64 *mc = uc->uc_mcontext;
    uint64_t *x = mc->__ss.__x;
    if (mc->__ss.__pc == g_island) {
        uint64_t seq = g_seq;
        struct trap_entry *e = &g_ring[seq % RING_N];
        e->lr = mc->__ss.__lr;
        e->x0 = x[0];
        e->x1 = x[1];
        e->x2 = x[2];
        e->x3 = x[3];
        e->x4 = x[4];
        e->wt = safe_read64(x[1]);
        e->conf8 = safe_read64(x[2] + 8);
        g_seq = seq + 1;
        x[16] = g_target;
        mc->__ss.__pc = g_island + 8; /* the island's br x16 */
        return;
    }
    if (mc->__ss.__pc == g_gmd_island) {
        uint64_t seq = g_gseq;
        struct gmd_entry *e = &g_gmd[seq % GMD_N];
        e->lr = mc->__ss.__lr;
        e->req = x[0];
        e->args = x[1];
        e->desc = x[2];
        /* SwiftUI's __swift_instantiateGenericMetadata helper saved its caller's
         * x30 at [sp+0x28] before calling through this island. */
        e->lr2 = safe_read64(mc->__ss.__sp + 0x28);
        e->bt[0] = e->lr2;
        uint64_t fp = mc->__ss.__fp;
        for (int k = 1; k < 6 && fp >= 0x100000; k++) {
            e->bt[k] = safe_read64(fp + 8);
            fp = safe_read64(fp);
        }
        for (int k = 0; k < 6; k++) e->a[k] = safe_read64(x[1] + (uint64_t)k * 8);
        g_gseq = seq + 1;
        x[16] = g_gmd_target;
        mc->__ss.__pc = g_gmd_island + 8;
        return;
    }
    if (mc->__ss.__pc == g_acw_island) {
        x[16] = (uint64_t)&acw_hook;
        mc->__ss.__pc = g_acw_island + 8;
        return;
    }
    signal(sig, SIG_DFL);
}

static void *trap_setup(void *arg) {
    (void)arg;
    /* SwiftUI can load well after launch, so keep waiting for it (up to about 1000 s). */
    for (int i = 0; i < 100000; i++) {
        uint64_t sw = image_header("/SwiftUI.framework/SwiftUI");
        if (sw) {
            uint64_t slide = sw - SWIFTUI_UNSLID;
            uint64_t island = ISLAND_UNSLID + slide;
            uint64_t target = ATW_UNSLID + slide;
            uint64_t gisland = GMD_ISLAND_UNSLID + slide;
            uint64_t gtarget = GMD_TARGET_UNSLID + slide;
            uint64_t aisland = ACW_ISLAND_UNSLID + slide;
            uint64_t atarget = ACW_TARGET_UNSLID + slide;
            uint32_t orig[3] = {0, 0, 0};
            uint32_t gorig[3] = {0, 0, 0};
            uint32_t aorig[3] = {0, 0, 0};
            mach_vm_size_t out = 0;
            mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)island, sizeof orig,
                                   (mach_vm_address_t)orig, &out);
            mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)gisland, sizeof gorig,
                                   (mach_vm_address_t)gorig, &out);
            mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)aisland, sizeof aorig,
                                   (mach_vm_address_t)aorig, &out);
            /* Patch only the islands we decoded: adrp x16; add x16; br x16. */
            if (orig[0] == 0xd0f99f50u && orig[2] == 0xd61f0200u &&
                gorig[0] == 0xd0f99f10u && gorig[2] == 0xd61f0200u &&
                aorig[0] == 0xf0f99f50u && aorig[2] == 0xd61f0200u) {
                uint64_t page = island & ~(TRAP_PAGE - 1);
                uint64_t gpage = gisland & ~(TRAP_PAGE - 1);
                uint64_t apage = aisland & ~(TRAP_PAGE - 1);
                int ok = 1;
                if (mach_vm_protect(mach_task_self(), page, TRAP_PAGE, FALSE,
                                    VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) ok = 0;
                if (ok && gpage != page &&
                    mach_vm_protect(mach_task_self(), gpage, TRAP_PAGE, FALSE,
                                    VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) ok = 0;
                if (ok && apage != page && apage != gpage &&
                    mach_vm_protect(mach_task_self(), apage, TRAP_PAGE, FALSE,
                                    VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) ok = 0;
                if (ok) {
                    g_target = target;
                    g_island = island;
                    g_gmd_target = gtarget;
                    g_gmd_island = gisland;
                    g_acw_target = atarget;
                    g_acw_island = aisland;
                    struct sigaction sa;
                    memset(&sa, 0, sizeof sa);
                    sa.sa_sigaction = trap_handler;
                    sa.sa_flags = SA_SIGINFO;
                    sigemptyset(&sa.sa_mask);
                    sigaction(SIGTRAP, &sa, NULL);
                    *(volatile uint32_t *)island = 0xd4200000u; /* brk #0 */
                    *(volatile uint32_t *)gisland = 0xd4200000u;
                    *(volatile uint32_t *)aisland = 0xd4200000u;
                    mach_vm_protect(mach_task_self(), page, TRAP_PAGE, FALSE,
                                    VM_PROT_READ | VM_PROT_EXECUTE);
                    if (gpage != page)
                        mach_vm_protect(mach_task_self(), gpage, TRAP_PAGE, FALSE,
                                        VM_PROT_READ | VM_PROT_EXECUTE);
                    if (apage != page && apage != gpage)
                        mach_vm_protect(mach_task_self(), apage, TRAP_PAGE, FALSE,
                                        VM_PROT_READ | VM_PROT_EXECUTE);
                }
            }
            return NULL;
        }
        usleep(10000);
    }
    return NULL;
}

__attribute__((constructor)) static void crashsnap_start(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = snap_handler;
    sa.sa_flags = SA_SIGINFO;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGSEGV, &sa, NULL);
    sigaction(SIGBUS, &sa, NULL);
    pthread_t t;
    if (pthread_create(&t, NULL, trap_setup, NULL) == 0) pthread_detach(t);
}
