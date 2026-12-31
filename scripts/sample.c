// macOS process counters: physical footprint, CPU time and attributed energy.
// Build: clang -O2 scripts/sample.c -o /tmp/dwall-sample
#include <stdio.h>
#include <stdlib.h>
#include <libproc.h>
#include <sys/resource.h>
#include <mach/mach_time.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    int pid = atoi(argv[1]), seconds = atoi(argv[2]);
    struct rusage_info_v6 prev = {0}, cur;
    mach_timebase_info_data_t tb;
    mach_timebase_info(&tb);
    double nanos = (double)tb.numer / tb.denom;
    uint64_t last = 0;
    puts("second,footprintMiB,cpuPercent,energyMilliwatts,idleWakeups");
    for (int i = 0; i <= seconds; i++) {
        if (proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&cur) != 0) {
            perror("proc_pid_rusage");
            return 1;
        }
        uint64_t now = mach_absolute_time();
        double elapsed = (now - last) * nanos;
        if (i) {
            double cpu = ((cur.ri_user_time - prev.ri_user_time) +
                          (cur.ri_system_time - prev.ri_system_time)) * nanos;
            double energy = cur.ri_energy_nj == 0 ? -1 :
                (cur.ri_energy_nj - prev.ri_energy_nj) * 1000.0 / elapsed;
            printf("%d,%.3f,%.3f,%.3f,%llu\n", i, cur.ri_phys_footprint / 1048576.0,
                   100 * cpu / elapsed, energy, cur.ri_pkg_idle_wkups - prev.ri_pkg_idle_wkups);
            fflush(stdout);
        }
        prev = cur;
        last = now;
        if (i < seconds) sleep(1);
    }
}
