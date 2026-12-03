# Brief: deepret-a fix round 4 (Sol R3: four reading-accuracy items; tight)

Same worktree, out dirs and rules as BRIEF-deepret-a-fix3.md: /mnt/ssd/r13-sol, branch deepret-a (HEAD
b38c77111), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type
`adb`; no stray files (scratch only under /mnt/ssd/deepret-a-fix3/). Smallest change that closes each;
no new mechanisms.

1. sleep-1.md:4135 / exynos9810-sleep.c:1835,1851: a last `cal retry=N` can also be an AP RTC read
   stall after the DAT retry. Make it unambiguous: write the `dat` crumb (without the tick value) right
   after the retry, then do the AP RTC read and record its result in a following crumb (or move the
   read after the CL0 re-arm). Update the table.
2. sleep-1.md:4137: the wdt -EIO/-EBUSY rows predict darkness, but crownlte-wdt-rearm-test.py:829,860
   shows a reset is possible (-EIO when the clock returns; -EBUSY when recovery already armed CL0). Say
   "self-reset not guaranteed" with those cases, not "dark".
3. sleep-1.md:4155 / :1630,:1851: `dat aprtc=+...` is emitted with TICCKSEL != 4; record TICCKSEL (or
   the tick rate) in the crumb, or omit the value when it is not 4. Table converts accordingly.
4. sleep-1.md:4185: for the bit-1 and bits-0+1 rows, verify the PMIC alarm via the `RTC alarm 0
   interrupt after PMIC wake arm #N` line or the irq_stats alarm counter (s2mps18-acpm.c:409,968), not
   /proc/interrupts IRQ 84 (parent line).
Tests for 1 and 3 (crumb order, TICCKSEL != 4), the sleep suite; mutants for the changed lines; W=1;
Image rebuilt. Report (under 8 lines): commits, file:line, tests, Image sha256.
