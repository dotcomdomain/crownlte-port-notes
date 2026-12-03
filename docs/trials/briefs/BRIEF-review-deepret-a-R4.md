# Review brief: deepret-a R4 (final, strict)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch deepret-a.
Round 4 (final, strict): review `git diff b38c77111 deepret-a` (27a57c740 code+tests: `dat left=N
aprtc=read|skip` right after the DAT retry, AP RTC read moved into a new `tick` crumb with ticcksel;
9d586e41c sleep-1.md 26.7/26.11) against your R3 findings (R3 brief
C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-deepret-a-R3.md; fix brief
BRIEF-deepret-a-fix4.md, same dir). Evidence and references as in BRIEF-review-deepret-a-R1.md.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. R3 items closed? (last `cal`/`dat`/`tick` unambiguous; wdt -EIO/-EBUSY rows; ticks only converted
   at ticcksel=4; PMIC alarm verified via its own line / irq_stats.)
2. Anything round 4 broke (crumb count bound, order).
3. Strict stopping rule as R3. If none blocks, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
