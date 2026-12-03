# Review brief: deep-sleep resume stall watch + reset routes (branch resume-a), R4 re-check (narrow)

Read-only source review of a Linux 6.12 change for the owner's own Galaxy Note9 (Exynos 9810). Do the
review yourself. Do not build, write no files, no phone access (never type `adb`). You may run the host
tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you create and remove.

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/r13-sol, branch resume-a: review `git show c3330bec7` (fix round 4 for your R3 findings plus a
lead addition; brief BRIEF-resume-a-fix4.md in this folder; coder notes sleep-1.md section 19.7), and the
whole `git diff f3eb3d09c c3330bec7` where needed. Earlier history: (commits 6f3e5f02e,
6fb55544b, 44dee2b44, 92bed1eaf = the change that won a blind comparison; c1ec13bfe, 53ff9cc83,
5a7a80b93 = follow-up for the judges' blockers, brief BRIEF-resume-a-followup.md in this folder).
Original task and evidence: BRIEF-deep-resume-hang.md (same folder). r17 vmlinux:
/mnt/ssd/int16-tools/ko-sleepu-r17/vmlinux. Built artifacts: /mnt/ssd/int16-tools/ko-sleepu-r18-pre/.
4.9 reference: /root/crownlte-hid-kernel. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any
VM; no recursive greps over /mnt/ssd; never `git worktree remove`.

## Focus
1. R3 HIGH closed? CL0 hold window dpm_prepare..dpm_complete: core/user ping, start, stop, set_timeout
   refused (s3c2410_wdt.c:1709, :832, :1080); CL0 runs on 80 s in the window, reloaded by the watch
   only on PM progress at most once a second (exynos9810-sleep-watch.c:786); kept-armed suspend keeps
   it (:2340); 30 s timing restored at window end. Can a healthy cycle (including a 15 s s2idle step
   waiting for its alarm, and the 60 s healthd poll) ever reach 80 s without PM progress and reset?
   Can the window be left set (e.g. an aborted suspend path) so the daily-like runtime watchdog stays
   held after resume?
2. R3 MED (STACKTRACE=n) closed (#ifdef at :513)?
3. Lead addition: for a non-watch panic inside an armed cycle, the panic notifier prints the compact
   CPU/GIC report first (:1113, :1044), then CL0 final stop; checked SWRESET binding for the soft
   lockup panic via e9sw_panic_kind() (header :277: armed cycle, exact message, hard-IRQ, TAINT).
   Safe from panic context? Narrow enough?
4. Only NORMAL findings and FAULT findings that leave the phone dark; others one line each.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 25 lines.
