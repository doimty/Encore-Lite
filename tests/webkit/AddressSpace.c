// Test whether this boot can accommodate WebKit's address reservation.
// No pages are touched, and a successful reservation is immediately released.
#include <mach/mach.h>
#include <sys/mman.h>
#include <sys/sysctl.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
    char args[4096] = {0};
    size_t len = sizeof args - 1;
    if (!sysctlbyname("kern.bootargs", args, &len, NULL, 0)) {
        const char *flag = "arm64_maxoffset=";
        char *value = strstr(args, flag);
        if (value) {
            unsigned long long offset = strtoull(value + strlen(flag), NULL, 0);
            printf("Address space override %.3f GiB\n", (double)offset / (1ULL<<30));
        } else puts("No address space override");
    }
    task_vm_info_data_t vm = {0};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count) == KERN_SUCCESS)
        printf("Process address ceiling %.3f GiB\n", (double)vm.max_address / (1ULL << 30));
    const unsigned sizes[] = {1, 4, 16, 36};
    int failed = 0;
    for (size_t i=0; i<sizeof(sizes)/sizeof(sizes[0]); i++) {
        size_t size = (size_t)sizes[i] << 30;
        void *base = mmap(NULL, size, PROT_NONE, MAP_PRIVATE|MAP_ANON, -1, 0);
        int error = errno;
        if (base == MAP_FAILED) {
            printf("Reserve %u GiB: %s\n",sizes[i],strerror(error));
            failed = 1;
        } else {
            printf("Reserve %u GiB: OK\n",sizes[i]);
            if(munmap(base,size)) return 2;
        }
    }
    return failed;
}
