# Brief: deep-b fix round 2 (Sol review R1 findings)

Same worktree, out dir and rules as C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-b-followup.md
(read it): /mnt/ssd/pa-sol, branch deep-b, HEAD 6e2afbae9; one or more new commits; Opus trailer;
no push; no phone; never type `adb`.

## Sol R1 findings on 6e2afbae9 (fix all)
1. MED NORMAL (inherited) — exynos9810-sleep.c:1255, kernel/power/suspend.c:505,
   drivers/base/power/wakeup.c:969: a counter-only wakeup after syscore suspend skips `.enter` and
   consumes the wakeup check; the resume recheck then labels the cycle `later-syscore-failed`,
   putting ordinary wakeups into refusal backoff (fewer deep sleeps on the daily kernel). Classify
   from the original suspend result / what actually happened in this cycle, never from a second
   pm_wakeup_pending() read. Host test for this exact sequence.
2. HIGH FAULT — :924, :946, :1279: arming can forward a stale CPU0 GRP2 event before the first
   readback; a cancel that detects a failed disarm still thaws CPUs and resumes idle with the
   hand-off possibly armed. Clear (or refuse on) stale CPU0 pending before arming (see the stale-event
   handling in cpuidle-exynos9810.c ~:495), and verify CPU0 disarmed on both cancel and resume before
   normal operation; if it cannot be verified, take the safest available action and log it (say
   which: e.g. retry disarm, then inhibit deep for the rest of the boot).
3. MED FAULT — :1084, :1327, kernel/cpu.c:1979: a secondary that CPU_ON rejects and stays off still
   lets the cycle count as `slept`. Record incomplete thaw as a fault, print it, and inhibit further
   deep cycles for this boot.
4. MED FAULT diagnostic gap — :460, kernel/cpu.c:863, arch/arm64/kernel/psci.c:49, sleep-1.md:675:
   `CPU_ON next` precedes more hotplug work (irq_lock_sparse etc.), so a missing return line cannot
   pinpoint EL3. Put a marker immediately before the SMC (and keep the one after), behind the same
   flag; fix the docs' wording ("NOT online" needs the controller to reach .wake).
5. MED FAULT — :919, :1271, samsung_tty.c:2251: new IRQ-off printks can flush a legacy console
   synchronously; with no_console_suspend a stalled Samsung UART TX can hang in an unbounded poll.
   Do not printk from IRQ-off paths: record state there and print later from a safe context
   (or use printk_deferred and say why it is safe). State which breadcrumbs survive a reset (pstore
   console) and make sure the most important ones are written early enough.
Also from R1: the trial logging override keys off plan_n and stays on after the plan finishes
(:831); make it stop when the plan is done (or justify).

Tests: extend the host tests for each item. Build Image in /mnt/ssd/pa-sol-out; W=1 clean.
Report (under 25 lines): commits, per-finding fix with file:line, tests, Image sha256.
