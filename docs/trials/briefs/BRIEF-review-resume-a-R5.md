# Review brief: deep-sleep resume stall watch + reset routes (branch resume-a), R5 re-check (narrow)

Read-only source review of a Linux 6.12 change for the owner's own Galaxy Note9 (Exynos 9810). Do the
review yourself. Do not build, write no files, no phone access (never type `adb`). You may run the host
tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you create and remove.

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/r13-sol, branch resume-a: review `git show 214d6419d` (fix round 5 for your R4 findings; brief
BRIEF-resume-a-fix5.md in this folder; coder notes sleep-1.md section 19.8), and the
whole `git diff f3eb3d09c 214d6419d` where needed. Earlier history: (commits 6f3e5f02e,
6fb55544b, 44dee2b44, 92bed1eaf = the change that won a blind comparison; c1ec13bfe, 53ff9cc83,
5a7a80b93 = follow-up for the judges' blockers, brief BRIEF-resume-a-followup.md in this folder).
Original task and evidence: BRIEF-deep-resume-hang.md (same folder). r17 vmlinux:
/mnt/ssd/int16-tools/ko-sleepu-r17/vmlinux. Built artifacts: /mnt/ssd/int16-tools/ko-sleepu-r18-pre/.
4.9 reference: /root/crownlte-hid-kernel. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any
VM; no recursive greps over /mnt/ssd; never `git worktree remove`.

## Focus
1. R4 items closed? (1) window end: CL0 stays on the 80 s count with a reload, 30 s timing restored
   by the next core ping under the same lock (s3c2410_wdt.c:1797, :815, :897) — can any healthy
   sequence still reset? (2) CL0 armed in s2idle only while the trial plan runs
   (samsung,keep-armed-in-plan-s2idle; s3c2410_wdt.c:2415, :2519, :1844; exynos9810-sleep.c:1636,
   :1734); (3) proven CL0 final stop before any output or GIC/CPU read in the notifier
   (exynos9810-sleep-watch.c:1156).
2. STOPPING RULE for this series: report NORMAL-reach findings and FAULT findings that leave the
   phone DARK in the next attended trial. If none remain, say APPROVE-for-trial and list the rest one
   line each.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 25 lines.
