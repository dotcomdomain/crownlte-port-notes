# Review brief: deepret-a R2 (CAL exit moved first on deep resume; crumbs gated; AP RTC safe-clock flag)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch deepret-a.
Round 2: review `git diff c829f95eb deepret-a` (dc6cf22bf code+tests, bf13fb7c4 sleep-1.md 26.7/26.9)
against your R1 findings (R1 brief C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-deepret-a-R1.md;
fix brief BRIEF-deepret-a-fix2.md, same dir; lead decision there: resume order as 4.9), then the whole
`git diff 7096257a1 deepret-a` once more for anything round 2 broke. Evidence and references as in the
R1 brief.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. The moved CAL exit (e9s_deep_exit() in .enter right after cpu_suspend() returns): is everything that
   runs before it safe without the CAL restore (sysregs, crumbs, PMU, ALIVE GPIO, FSYS/PERIC pad
   restore - compare with 4.9's order), does anything that used to run before it in syscore depend on
   running before it, is the aborted/error/earlywakeup path still right, is s2idle untouched, and does it
   close the MCT tick_resume / Q-channel ordering suspect?
2. R1 items closed? (CL0 re-arm after CAL exit; RAM-only `ret` first and gated PMU reads; aprtc_apb_off
   on every AP RTC access path incl. panic; deep_return proof incl. WTCNT and reset routing; the
   rewritten 26.7 reading tables.)
3. Strict stopping rule: only findings that could hurt daily use, hang/reset a healthy deep or s2idle
   cycle, let trial-only code act in daily use, make r25's crumbs misleading, or lose a needed wake
   block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
