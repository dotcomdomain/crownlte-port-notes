# Review brief: deep-sleep resume stall watch + reset routes (branch resume-a), R3 re-check (narrow)

Read-only source review of a Linux 6.12 change for the owner's own Galaxy Note9 (Exynos 9810). Do the
review yourself. Do not build, write no files, no phone access (never type `adb`). You may run the host
tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you create and remove.

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/r13-sol, branch resume-a: review `git diff c91eafed7 0e40589ef` (fix round 3 for your
R2 findings, brief BRIEF-resume-a-fix3.md in this folder with the lead's decisions; coder notes sleep-1.md section 19.6), and the
whole `git diff f3eb3d09c 0e40589ef` where needed. Earlier history: (commits 6f3e5f02e,
6fb55544b, 44dee2b44, 92bed1eaf = the change that won a blind comparison; c1ec13bfe, 53ff9cc83,
5a7a80b93 = follow-up for the judges' blockers, brief BRIEF-resume-a-followup.md in this folder).
Original task and evidence: BRIEF-deep-resume-hang.md (same folder). r17 vmlinux:
/mnt/ssd/int16-tools/ko-sleepu-r17/vmlinux. Built artifacts: /mnt/ssd/int16-tools/ko-sleepu-r18-pre/.
4.9 reference: /root/crownlte-hid-kernel. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any
VM; no recursive greps over /mnt/ssd; never `git worktree remove`.

## Focus
1. Are R2 items closed? Lead decisions to respect (not findings): 60 s no-progress budget + 180 s cap
   (softlockup_panic covers the GIC livelock); trial-only CL0 armed through s2idle with 60 s.
   Coder's claims: re-entrant recovery claims CL0 first, re-asserts + proves before panic() and in the
   panic notifier (s3c2410_wdt.c:1773, sleep-watch.c:617, :959); recovery writes its own probe-time
   timing with a counter reload unconditionally (wdt.c:676, :1799, :2084); stack output 1 line/task,
   10 frames, max 4 tasks, 1 KiB reserved for CL0 lines (sleep-watch.c:598, :133).
2. Only report NORMAL-reach findings and FAULT findings that would leave the phone DARK (no reset at
   all) in the next trial; list other FAULT items in one line each at the end.
3. Daily kernel unchanged in behaviour?

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 25 lines.
