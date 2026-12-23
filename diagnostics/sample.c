// Samples the main thread of a running process: sample <pid> [count]. Prints each stack as image+offset, innermost
// first, for apps that hang without a crash report. Needs the task-port entitlements in sample.ents.
#include <mach-o/dyld_images.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern kern_return_t mach_vm_read_overwrite(vm_map_t, uint64_t, uint64_t, uint64_t, uint64_t *);
struct image { uint64_t base, end; char path[256]; };
static struct image *images;
static unsigned imageCount;
static task_t task;

static int get(uint64_t address, void *out, size_t size) {
    uint64_t got = 0;
    return mach_vm_read_overwrite(task, address, size, (uint64_t)(uintptr_t)out, &got) == KERN_SUCCESS && got == size;
}
static void load(void) {
    struct task_dyld_info info;
    mach_msg_type_number_t n = TASK_DYLD_INFO_COUNT;
    if (task_info(task, TASK_DYLD_INFO, (task_info_t)&info, &n)) return;
    struct dyld_all_image_infos all;
    if (!get(info.all_image_info_addr, &all, sizeof all)) return;
    struct dyld_image_info *list = malloc(all.infoArrayCount * sizeof *list);
    if (!get((uint64_t)all.infoArray, list, all.infoArrayCount * sizeof *list)) return;
    images = calloc(all.infoArrayCount, sizeof *images);
    for (unsigned i = 0; i < all.infoArrayCount; i++) {
        struct image *im = &images[imageCount];
        struct mach_header_64 h;
        im->base = (uint64_t)list[i].imageLoadAddress;
        if (!get(im->base, &h, sizeof h) || h.sizeofcmds > 1 << 20) continue;
        char *commands = malloc(h.sizeofcmds), *p = commands;
        if (get(im->base + sizeof h, commands, h.sizeofcmds))
            for (unsigned c = 0; c < h.ncmds; c++, p += ((struct load_command *)p)->cmdsize) {
                struct segment_command_64 *s = (void *)p;
                if (s->cmd == LC_SEGMENT_64 && !strcmp(s->segname, "__TEXT")) im->end = im->base + s->vmsize;
            }
        free(commands);
        for (int k = 0; k < 255 && get((uint64_t)list[i].imageFilePath + k, im->path + k, 1) && im->path[k]; k++) {}
        imageCount++;
    }
}
static void show(uint64_t pc) {
    pc &= 0x7fffffffffULL | 0xf000000000ULL;
    for (unsigned i = 0; i < imageCount; i++)
        if (pc >= images[i].base && pc < images[i].end) {
            const char *slash = strrchr(images[i].path, '/');
            printf(" %s+%#llx", slash ? slash + 1 : images[i].path, pc - images[i].base);
            return;
        }
    printf(" %#llx", pc);
}
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    int error = task_for_pid(mach_task_self(), atoi(argv[1]), &task), count = argc > 2 ? atoi(argv[2]) : 5;
    if (error) { printf("task_for_pid: %s\n", mach_error_string(error)); return 1; }
    load();
    thread_act_array_t threads;
    mach_msg_type_number_t n;
    if (task_threads(task, &threads, &n) || !n) return 1;
    for (int s = 0; s < count; s++, usleep(100000)) {
        arm_thread_state64_t state;
        mach_msg_type_number_t size = ARM_THREAD_STATE64_COUNT;
        if (thread_suspend(threads[0])) return 1;
        error = thread_get_state(threads[0], ARM_THREAD_STATE64, (thread_state_t)&state, &size);
        uint64_t pcs[90]; int depth = 0;
        if (!error) {
            pcs[depth++] = arm_thread_state64_get_pc(state);
            pcs[depth++] = arm_thread_state64_get_lr(state);
            uint64_t frame = arm_thread_state64_get_fp(state), pair[2];
            while (depth < 90 && frame && get(frame, pair, sizeof pair) && pair[0] != frame) { pcs[depth++] = pair[1]; frame = pair[0]; }
        }
        thread_resume(threads[0]);
        printf("sample %d:", s);
        for (int i = 0; i < depth; i++) { printf("\n %2d", i); show(pcs[i]); }
        printf("\n");
    }
}
