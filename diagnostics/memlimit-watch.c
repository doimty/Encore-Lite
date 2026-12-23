// memlimit-watch <seconds>: for every widget-sized process under an app container (path contains ".appex/"), print each
// change of its memory limit as the kernel holds it, with its footprint and the time since it was first seen (root).
#include <mach/mach_time.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

extern int memorystatus_control(uint32_t command, int32_t pid, uint32_t flags, void *buffer, size_t buffersize);
extern int proc_listallpids(void *buffer, int buffersize);
extern int proc_pidpath(int pid, void *buffer, uint32_t buffersize);
extern int proc_pid_rusage(int pid, int flavor, rusage_info_t *buffer);

struct limits { int32_t active; uint32_t active_attr; int32_t inactive; uint32_t inactive_attr; };

int main(int argc, char **argv) {
    static struct { int pid, active, inactive, gone; uint64_t first, footprint; char name[64]; } seen[256];
    static int pids[4096];
    int count = 0;
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    uint64_t end = mach_absolute_time() + (uint64_t)atoi(argv[1]) * 1000000000ull * base.denom / base.numer;
    setvbuf(stdout, NULL, _IOLBF, 0);
    while (mach_absolute_time() < end) {
        int n = proc_listallpids(pids, sizeof pids);
        for (int i = 0; i < n; i++) {
            char path[1024];
            if (proc_pidpath(pids[i], path, sizeof path) <= 0 || !strstr(path, ".appex/") || !strstr(path, "/containers/")) continue;
            if (!strstr(path, "idget")) continue;
            int s = 0;
            while (s < count && seen[s].pid != pids[i]) s++;
            if (s == count) {
                if (count == 256) continue;
                seen[s].pid = pids[i];
                seen[s].first = mach_absolute_time();
                seen[s].active = seen[s].inactive = -2;
                strlcpy(seen[s].name, strrchr(path, '/') + 1, sizeof seen[s].name);
                count++;
            }
        }
        for (int s = 0; s < count; s++) {
            if (seen[s].gone) continue;
            double ms = (double)(mach_absolute_time() - seen[s].first) * base.numer / base.denom / 1e6;
            struct rusage_info_v4 usage;
            struct limits l = {0};
            if (proc_pid_rusage(seen[s].pid, RUSAGE_INFO_V4, (rusage_info_t *)&usage) ||
                memorystatus_control(8 /* get memlimit properties */, seen[s].pid, 0, &l, sizeof l)) {
                seen[s].gone = 1;
                printf("%8.0f ms %-6d %-28s exited, last footprint %.1f MB\n", ms, seen[s].pid, seen[s].name, seen[s].footprint / 1048576.0);
                continue;
            }
            seen[s].footprint = usage.ri_phys_footprint;
            if (l.active != seen[s].active || l.inactive != seen[s].inactive) {
                seen[s].active = l.active;
                seen[s].inactive = l.inactive;
                printf("%8.0f ms %-6d %-28s limit active=%d(%u) inactive=%d(%u) footprint %.1f MB\n", ms, seen[s].pid, seen[s].name,
                       l.active, l.active_attr, l.inactive, l.inactive_attr, usage.ri_phys_footprint / 1048576.0);
            }
        }
        usleep(1000);
    }
    return 0;
}
