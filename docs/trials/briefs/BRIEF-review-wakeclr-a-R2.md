# Review brief: wakeclr-a R2 (wake status clear moved to .prepare_late)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wakeclr-a.
Round 2: review `git diff 4d64632e5 wakeclr-a` (cd49f611b: e9s_prepare_late() clears WAKEUP_STAT/
WAKEUP_STAT2 for deep cycles only, .enter only reads; 1c6c5ccf5: sleep-1.md 24.7/24.8) against your R1
findings (R1 brief C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-wakeclr-a-R1.md; fix brief
BRIEF-wakeclr-a-fix2.md, same dir), then the whole `git diff 3f048e8df wakeclr-a` once more for anything
round 2 broke. Evidence and references as in the R1 brief.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. R1 HIGH closed? Check the 6.12 kernel/power/suspend.c order (prepare_late after dpm_suspend_noirq,
   before CPU freeze, IRQs off, syscore and the final pm_wakeup_pending()), that every needed wake
   (power key, RTC alarm, charger/PMIC, USB) has a wake-armed IRQ so an edge after the clear aborts via
   pm_system_wakeup, and that nothing writes the status after IRQs go off. The PMU-latch-only sources
   Opus lists (CP/CHUB/VTS, all of WAKEUP_STAT2): is "nothing waits for them" right on this port?
2. The hook itself: deep-only test at prepare_late time (arbiter decision already final?), its
   failure/abort paths (.wake/.finish still balanced when prepare_late or a later step aborts), log
   bound.
3. Strict stopping rule: only findings that could lose a needed wake event in normal use, break
   BT/UART, keep deep sleep from completing, break a healthy s2idle or deep cycle, or hang/crash the
   phone block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
