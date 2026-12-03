# Review brief: deep-sleep refusal / undo fix (branch deep-b), R1

Read-only source review of a Linux 6.12 power-management change for the owner's own Galaxy Note9
(Exynos 9810). Do the review yourself. Do not build, write no files, no phone access (never type
`adb`).

## Where (gekko: Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`)
Worktree /mnt/ssd/pa-sol, branch deep-b: `git diff 64e45fa5b 6e2afbae9` (two commits: 3a965a160 the
fix, 6e2afbae9 a diagnostics/docs follow-up). 4.9 reference: /root/crownlte-hid-kernel. You may run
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
1. Daily-kernel safety of every path: normal deep sleep, a real pending wakeup at each stage, each
   refusal, CAL error, PSCI returning early, a CPU that fails to come online. Can any path hang,
   leave CPU0's PMU/GRP2/INFORM state wrong, or really sleep in a refused state?
2. Ordering against other syscore callbacks now that arming moved into `.enter`.
3. The new logging: printk from contexts that cannot print (IRQs off, CPU not online), log volume
   per cycle, the psci.c flag (arch code touched: is it safe when the driver is absent?).
4. The `_cpuslocked` change: correct lock state at probe?
5. Will the next phone run (same r16 DTB, 15 s deep step) show where a hang stops if it recurs?

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned. Under 35 lines.
