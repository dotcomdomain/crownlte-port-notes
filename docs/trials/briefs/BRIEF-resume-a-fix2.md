# Brief: resume-a fix round 2 (Sol review R1 findings)

Same worktree, out dir and rules as C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-resume-a-followup.md
(read it): /mnt/ssd/r13-sol, branch resume-a, HEAD 5a7a80b93; new commit(s); Opus trailer; no push; no
phone; never type `adb`. Refresh /mnt/ssd/int16-tools/ko-sleepu-r18-pre with the new artifacts at the end.

## Sol R1 findings (fix all; NORMAL first)
1. MED NORMAL — exynos9810-sleep-watch.c:444-452,480, kernel/time/tick-common.c:537-563: the 15 s
   budget is monotonic time; if a CPU falls back to ordinary idle monotonic time advances, so a
   healthy s2idle cycle waiting for its wake alarm, or a healthy slow device cycle, can trip the
   watch and force a panic + reset. The watch must only fire on a real stall: measure only phases
   where the system is executing suspend/resume work (exclude time the platform is legitimately
   asleep, e.g. the s2idle loop / firmware sleep), and/or require evidence of no progress (no
   callback completed and the same CPU's interrupted pc/stack unchanged across samples) before
   acting. Pick a budget with a margin over the slowest healthy cycle seen (r15-r17 timings in
   their run dirs) and justify it.
2. HIGH FAULT — s3c2410_wdt.c:1614-1661: a wedged PMU regmap lock blocks stage 2 in
   regmap_update_bits() before panic() and SWRESET (and the panic notifier the same way). Use
   lock-free / trylock paths for every register access on the recovery path (direct MMIO with a
   bounded trylock fallback), never block.
3. HIGH FAULT — :1614, :2053-2059: after the 100 ms trylock expires the re-arm writes without
   wdt->lock; a delayed suspend callback that already passed its stop check can stop or mask CL0 after
   the proof reads. Make the re-arm and the suspend stop mutually exclusive in all orders (e.g. a
   sticky "recovery owns CL0" flag checked by suspend under its lock before stopping/masking, set
   before the re-arm), and extend the host test with that interleaving.
4. MED FAULT — exynos9810-diagnostic-restart.c:629-645: the SWRESET exception ignores the CPU
   reset-disable bit at 0x41c; add that check (as design r8 A4.2 does). And for any future combined
   build with the panic-restart series: make the two trial routes mutually exclusive at build/DT
   level (refuse to probe sleep-watch's SWRESET exception if the panic-restart marker is present),
   say how.
5. MED FAULT — sleep-watch.c:436-437,633: a fatal SError on the same CPU after the marker store can
   win panic election and inherit the SWRESET exception. Bind the exception to the exact panic the
   watch raised (e.g. a unique panic message/token checked in the guard, or a marker set from inside
   the panic path only when the panic reason is the watch's), not to the CPU.
6. MED FAULT — s3c2410_wdt.c:2095-2103: a delayed deep-resume callback can restore the shorter
   runtime prescaler after the final stop, so CL0 can beat panic=30 or a short userspace timeout can
   cut the dump. Once recovery owns CL0 (item 3 flag), resume must not touch the prescaler/timeout.
7. MED FAULT — sleep-watch.c:408-449: hrtimer_forward_now from the old expiry leaves almost no time
   for IPI answers after a late report; stage 2 prints up to 32 task stacks under a raw lock before
   re-arm and can push the first CPU/GIC lines out of the 16 KiB records. Re-arm CL0 FIRST, then
   print in priority order (CPU/GIC lines first, compact), cap total output to fit the records, and
   schedule the stage-2 deadline relative to now.
Also note Sol's residual: a stall with all s2idle ticks frozen leaves both detectors silent while CL0
is off — say whether CL0 stays armed through s2idle in the trial (and if not, whether it can).

Tests for each (host tests, interleavings), W=1 clean, Image + DTB rebuilt, ko dir refreshed.
Report (under 25 lines): commits, per-item fix with file:line, the new budget and why, tests, hashes.
