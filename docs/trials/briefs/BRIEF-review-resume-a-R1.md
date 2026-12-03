# Review brief: deep-sleep resume stall watch + reset routes (branch resume-a), R1

Read-only source review of a Linux 6.12 change for the owner's own Galaxy Note9 (Exynos 9810). Do the
review yourself. Do not build, write no files, no phone access (never type `adb`). You may run the host
tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you create and remove.

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/r13-sol, branch resume-a: `git diff f3eb3d09c 5a7a80b93` (commits 6f3e5f02e,
6fb55544b, 44dee2b44, 92bed1eaf = the change that won a blind comparison; c1ec13bfe, 53ff9cc83,
5a7a80b93 = follow-up for the judges' blockers, brief BRIEF-resume-a-followup.md in this folder).
Original task and evidence: BRIEF-deep-resume-hang.md (same folder). r17 vmlinux:
/mnt/ssd/int16-tools/ko-sleepu-r17/vmlinux. Built artifacts: /mnt/ssd/int16-tools/ko-sleepu-r18-pre/.
4.9 reference: /root/crownlte-hid-kernel. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any
VM; no recursive greps over /mnt/ssd; never `git worktree remove`.

## Focus
1. Will the next trial really end a resume stall with the phone back on Lineage and no button press?
   Trace: sleep-watch hard hrtimer (15 s awake budget, dpm_prepare..dpm_complete) -> stall report ->
   CL0 re-arm with PMU routing + WTCNT checks (60 s) -> panic -> panic=30 -> restart guard's narrow
   checked-SWRESET exception (only for the sleep-watch panic, trial DT property) -> CL0 backstop.
   Also the panic-notifier re-arm for any panic inside a cycle, and softlockup_panic=1.
2. The s3c2410_wdt changes are also in the daily kernel: suspend masks PMU reset in the same lock
   section as the stop; re-arm after a deep-lost counter; re-arm of a counter that is off "for any
   other reason". Is any of this unsafe or a behaviour change for the daily kernel (watchdog running
   when it should be stopped, resets during normal suspend, userspace /dev/watchdog semantics)?
3. The restart guard exception: is it narrow enough (cannot fire for other panics or restarts), and
   does it conflict with the separate panic-restart design (C:\Users\Patrick\tools\panic-restart-design-r8.md)?
4. Stall report safety from hard-IRQ context (desc->lock trylock with IRQs off inside RCU, GIC
   register reads, printing volume vs the 16 KiB pstore records).
5. Anything that could make a normal (non-stalled) deep or s2idle cycle fail or reset the phone.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 35 lines.
