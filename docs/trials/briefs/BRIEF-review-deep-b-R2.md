# Review brief: deep-sleep refusal / undo fix (branch deep-b), R2 re-check

Read-only source review of a Linux 6.12 power-management change for the owner's own Galaxy Note9
(Exynos 9810). Do the review yourself. Do not build, write no files, no phone access (never type
`adb`).

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/pa-sol, branch deep-b: review `git diff 6e2afbae9 f3eb3d09c` (fix round 2 for your
R1 findings, listed in BRIEF-deep-b-fix2.md in this folder) and re-read the whole
`git diff 64e45fa5b f3eb3d09c` where needed. 4.9 reference: /root/crownlte-hid-kernel. You may run
the host tests under tools/testing/crownlte/ if they write only to a fresh /tmp dir you remove.
NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd;
never `git worktree remove`.

## Context
Phone run r16 (evidence C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r16-run-20261125-190019\):
deep entry refused (`cal_pm_enter(8) -5 ... INFORM0=0x4`), undone, then the phone hung after
`Enabling non-boot CPUs` until the 60 s watchdog reset it. Root cause of the refusal (agreed): the
driver expected INFORM0 = 8 while the CAL writes CPU_INFORM_SLEEP = 4. The hang cause is not proven.
deep-b arms SYS_SLEEP inside `.enter` after all syscore callbacks and gates; a cancel before PSCI
only runs cal_cpu_enable(CPU0); firmware returns keep the vendor earlywakeup/exit. The follow-up adds
per-CPU thaw lines printed only by online CPUs, a cancel line with pre-reset GRP2/INFORM state, a
psci.c CPU_ON-returned line behind a flag, `_cpuslocked` hotplug registration, docs.
Task brief: BRIEF-deep-refusal-hang.md; follow-up brief: BRIEF-deep-b-followup.md (same folder).

## Focus
1. Are R1 findings 1-5 and the log-override item closed? Coder's claims: (1) suspend core change:
   suspend_enter() records why it skipped .enter (kernel/power/suspend.c ~:271, ~:514,
   include/linux/suspend.h ~:230), read via e9810_enter_skipped() (exynos9810-sleep.c:1397), no
   second pm_wakeup_pending(); (2) stale CPU0 pending cleared before cal_pm_enter (:1056),
   e9s_cpu0_disarm() (:993) on every cancel (:1039) and firmware return (:1431), last resort = fault +
   exynos9810_cpuidle_disable_deep() (WFI only); (3) .wake compares against CPUs online at .prepare
   (:1211, :1230), thaw-fault outcome never "slept"; (4) psci.c:52 `CPU_ON call` right before the SMC;
   (5) no printk in IRQ-off paths: 16-line buffer (:345) flushed from process context.
2. The suspend-core change is generic kernel code: is it correct and harmless for every other
   suspend path and platform (s2idle, pm_test, other syscore users)? Any API/ABI or locking issue?
3. exynos9810_cpuidle_disable_deep(): safe to call from that context; reversible only by reboot.
4. New regressions; can any path still hang or really sleep in a refused state?

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 35 lines.
