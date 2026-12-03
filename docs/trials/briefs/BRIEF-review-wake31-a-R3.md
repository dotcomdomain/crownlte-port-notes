# Review brief: wake31-a R3 (deep sleep woken at 0 ms; USI clock request at entry)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wake31-a.
Round 3 (final, strict): review `git diff 4784a38e4 wake31-a` (3d6c3d0ec console port, c4b0d84e8
WAKEUP_STAT2 note, 3f048e8df sleep-1.md 23.8) against your R2 findings (fix brief:
C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-wake31-a-fix3.md; lead decision there: console ports
left untouched instead of new locking), then the whole `git diff f2e75fd6a wake31-a` once more. Evidence and 4.9
references as in the R1 brief (C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-wake31-a-R1.md). DTB unchanged since R1 (/mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb).
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. R2 items closed? (no console write path can see TX mode cleared; console output kept across deep
   suspend_noirq and abort; the per-suspend may_stop report from UART to its USI wrapper: ordering,
   stale report after abort, non-USI parents, failed port; one aggregated STAT2 note.)
2. Anything round 3 broke in the BT UART deep path R2 approved.
3. Strict stopping rule: only findings that could break BT/UART in normal use on this phone, keep deep
   sleep from completing, break a healthy s2idle or deep cycle, lose a needed wake source, or hang/crash
   the phone block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
