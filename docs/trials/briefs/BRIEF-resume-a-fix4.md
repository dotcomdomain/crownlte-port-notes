# Brief: resume-a fix round 4 (two small items) — last before r18

Same worktree, out dir and rules as BRIEF-resume-a-followup.md: /mnt/ssd/r13-sol, branch resume-a, HEAD
0e40589ef; one commit; Opus trailer; no push; no phone; never type `adb`. Refresh
/mnt/ssd/int16-tools/ko-sleepu-r18-pre at the end (another task is packing r18 from that dir right
now; write the new files under new names first, then replace atomically with mv, and update
SHA256SUMS/PROVENANCE last).

1. HIGH FAULT (would leave the phone dark) — s3c2410_wdt.c:818,2189, watchdog_core.c:328,
   exynos9810-sleep-watch.c:803: with CL0 kept counting through s2idle in the trial, if the 15 s wake
   alarm is missed while a CPU still runs timers and schedules, watchdogd keeps reloading CL0, and the
   sleep watch has cancelled its timer inside s2idle_enter(), so nothing resets the phone. Fix: in the
   trial (sleep-watch node present) suppress CL0 keepalives from the watchdog core for the suspend
   window (from the sleep watch's arming at dpm_prepare until resume complete), restore them after;
   make sure an ordinary user-space /dev/watchdog keepalive can't revive it either during that
   window. Host test for: missed wake in s2idle -> CL0 expires.
2. MED NORMAL (build) — exynos9810-sleep-watch.c:598: with STACKTRACE=n the new stack API is
   undeclared and the build fails. Guard it (IS_ENABLED(CONFIG_STACKTRACE) / #ifdef, print nothing
   or a fallback), or select STACKTRACE from the trial driver's Kconfig; prove with a compile of that
   object with STACKTRACE off (a throwaway config in your out dir copy is NOT allowed — use
   `make ... drivers/soc/samsung/exynos9810-sleep-watch.o` with a temporary .config edit restored
   afterwards, or reason it from the preprocessor; say which).
Also (LOW, optional if trivial): a keepalive in flight overwriting WTCNT after the proof — covered by
item 1's suppression?

Tests, W=1, Image rebuilt (DTB unchanged unless needed). Report (under 15 lines): commit, fix
file:line, tests, new Image sha256, ko dir state.
