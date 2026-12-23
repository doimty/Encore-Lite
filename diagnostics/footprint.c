// footprint <seconds> <path substring>...: sample processes whose executable path contains a substring and
// print each one's largest physical footprint (the figure iOS compares against a process's memory limit).
// With RAISE=<MB> in the environment (root), keep lifting their limit, to measure what they actually need.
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

int main(int argc, char **argv) {
    static struct { int pid; uint64_t peak; char path[1024]; } seen[256];
    static int pids[4096];
    int count = 0, seconds = argc > 1 ? atoi(argv[1]) : 30;
    int raise = getenv("RAISE") ? atoi(getenv("RAISE")) : 0;
    for (int tick = 0; tick < seconds * 100; tick++, usleep(10000)) {
        int n = proc_listallpids(pids, sizeof pids);
        for (int i = 0; i < n; i++) {
            char path[1024];
            if (proc_pidpath(pids[i], path, sizeof path) <= 0) continue;
            int wanted = 0;
            for (int a = 2; a < argc; a++) wanted |= strstr(path, argv[a]) != NULL;
            struct rusage_info_v4 usage;
            if (wanted && raise) memorystatus_control(6 /* set task limit */, pids[i], raise, NULL, 0);
            if (!wanted || proc_pid_rusage(pids[i], RUSAGE_INFO_V4, (rusage_info_t *)&usage)) continue;
            int s = 0;
            while (s < count && seen[s].pid != pids[i]) s++;
            if (s == count) {
                if (count == 256) continue;
                seen[count].pid = pids[i];
                strlcpy(seen[count++].path, path, sizeof seen[0].path);
            }
            if (usage.ri_lifetime_max_phys_footprint > seen[s].peak) seen[s].peak = usage.ri_lifetime_max_phys_footprint;
        }
    }
    for (int s = 0; s < count; s++) {
        const char *name = strrchr(seen[s].path, '/');
        printf("%6.1f MB  pid %-6d %s\n", seen[s].peak / 1048576.0, seen[s].pid, name ? name + 1 : seen[s].path);
    }
    return 0;
}
