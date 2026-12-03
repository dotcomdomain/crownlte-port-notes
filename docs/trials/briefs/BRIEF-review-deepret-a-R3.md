# Review brief: deepret-a R3 (final, strict)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch deepret-a.
Round 3 (final, strict): review `git diff bf13fb7c4 deepret-a` (b5fcc1339 code+tests: AP RTC arming
clears a leftover comparator/pending first; `cal retry=` + new `dat` crumb with AP RTC ticks;
b38c77111 sleep-1.md 26.7/26.8.4/26.10) against your R2 findings (R2 brief
C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-deepret-a-R2.md; fix brief
BRIEF-deepret-a-fix3.md, same dir), then the whole `git diff 7096257a1 deepret-a` once more. Evidence
and references as in BRIEF-review-deepret-a-R1.md (same dir).
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. R2 items closed? (leftover AP RTC alarm/pending cleared and verified before arming, skip path;
   elapsed time from RTC-backed suspended + AP RTC ticks; `cal retry=` / `dat` crumbs make the last crumb
   unambiguous; wdt -EIO/-EBUSY rows; bit 1 / bits 0+1 rows.)
2. Anything round 3 broke (the new `dat` crumb's AP RTC read only when safe; crumb bounds).
3. Strict stopping rule: only findings that could hurt daily use, hang/reset a healthy deep or s2idle
   cycle, let trial-only code act in daily use, make r25's crumbs misleading, or lose a needed wake
   block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
