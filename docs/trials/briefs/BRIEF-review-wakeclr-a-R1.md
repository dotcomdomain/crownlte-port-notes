# Review brief: wakeclr-a R1 (wake status already set before deep entry)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wakeclr-a.
Review `git diff 3f048e8df wakeclr-a`: eef4e294f (exynos9810-sleep.c e9s_wake_status_clear() in
e9s_enter(): write 0 to WAKEUP_STAT/WAKEUP_STAT2, write the value back if still set; post-clear 100 us
read-back line), 1b3d82716 (sleep-1.md 24), c4e0a4d12 (exynos-usi.c deep stop writes USI_OPTION 0x4 as
4.9 instead of 0x5; resume restores the cleared bit; read-back line), 4d64632e5 (sleep-1.md 24.7). Task
briefs: C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-deep-stale-wakestat.md and
BRIEF-wakeclr-a-usi4.md (same dir). r22 evidence (read-only; device data: quote kernel lines only):
C:/Users/Patrick/tools/trial-romram-20261104/int16-sleepu-r22-run-20261126-220045/. Earlier context:
BRIEF-review-wake31-a-R1.md..R3.md (same dir; wake31-a approved at 3f048e8df). 4.9 reference sources as
cited in sleep-1.md 20-24.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. Diagnosis: 4.9/CAL never write 0x600/0x640 (check the cited CAL sequences and exynos-pm.c); the r22
   pre-entry status cannot tell a stale latch from a live source. Agree? Better explanation?
2. The clear: register semantics (write 0 vs write-1-to-clear; what the write-back does if the register
   is W1C, RW or RO; could either write disturb the PMU's own sleep sequencing, the CAL armed state or
   the wake masks?), its place in e9s_enter() (after the last pm_wakeup_pending() check, before the
   call: can a real wake event that arrives in that window be lost so the phone sleeps through it -
   power key, RTC alarm, charger, incoming call/modem?), and the 100 us settle in that context.
3. USI 0x4: K49 citation, bit 0 meaning, resume restore incl. aborted suspend and a stop that did not
   hold; no effect on s2idle, console ports or other SoCs (R3 scope kept).
4. Stopping rule: only findings that could lose a needed wake event in normal use, break BT/UART, keep
   deep sleep from completing, break a healthy s2idle or deep cycle, or hang/crash the phone block
   approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
