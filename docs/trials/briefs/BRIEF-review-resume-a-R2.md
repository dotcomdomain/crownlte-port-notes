# Review brief: deep-sleep resume stall watch + reset routes (branch resume-a), R2 re-check

Read-only source review of a Linux 6.12 change for the owner's own Galaxy Note9 (Exynos 9810). Do the
review yourself. Do not build, write no files, no phone access (never type `adb`). You may run the host
tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you create and remove.

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/r13-sol, branch resume-a: review `git diff 5a7a80b93 c91eafed7` (fix round 2 for your
R1 findings, brief BRIEF-resume-a-fix2.md in this folder; coder notes sleep-1.md section 19.5), and the
whole `git diff f3eb3d09c c91eafed7` where needed. Earlier history: (commits 6f3e5f02e,
6fb55544b, 44dee2b44, 92bed1eaf = the change that won a blind comparison; c1ec13bfe, 53ff9cc83,
5a7a80b93 = follow-up for the judges' blockers, brief BRIEF-resume-a-followup.md in this folder).
Original task and evidence: BRIEF-deep-resume-hang.md (same folder). r17 vmlinux:
/mnt/ssd/int16-tools/ko-sleepu-r17/vmlinux. Built artifacts: /mnt/ssd/int16-tools/ko-sleepu-r18-pre/.
4.9 reference: /root/crownlte-hid-kernel. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any
VM; no recursive greps over /mnt/ssd; never `git worktree remove`.

## Focus
1. Are R1 items 1-7 closed? Coder's claims: (1) only awake time counts, s2idle wait excluded
   (sleep-watch.c:745), stuck = 15 s awake with no PM progress or 120 s awake total
   (exynos9810-sleep-watch.h:213), stage 2 re-checks progress (h:235); (2) PMU via private direct MMIO,
   never the regmap lock (s3c2410_wdt.c:630, :1857); (3) sticky `rescue` flag, suspend/resume/start/
   stop/timeout refuse and undo (wdt.c:738, :2289); (4) 0x41c&0x3 checked before/after DFD prep
   (restart.c:646/653), probe refuses with the panic-restart marker/config (restart.c:678); (5) per-boot
   random token in the panic message, exact binding, any other or nested panic unbinds (h:249,
   sleep-watch.c:897); (6) resume leaves CL0 alone once rescued (wdt.c:2324), backstop from hardware
   prescaler+WTDAT (wdt.c:1806); (7) stage 2 +300 ms after the report, CL0 first, no print under the
   raw lock, output capped 10 KiB.
2. False positives on healthy cycles (the budget reasoning in the coder report: slowest healthy cycle
   355 ms awake, longest PM gap 130 ms; no healthy deep resume recorded yet).
3. Daily-kernel effect of the s3c2410_wdt changes (rescue flag paths refuse user stop/timeout only
   while rescued?).
4. New regressions.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 35 lines.
