# Brief: deep sleep refused by cal_pm_enter, then the phone hangs bringing CPUs back (r16)

Goal: (1) find why the deep entry was refused, and (2) make a refused/undone deep entry always
return to a working system (the daily kernel will hit this path: a hang here = a dead phone until
the watchdog resets it). Fix both if you can; (2) is mandatory.

## Evidence (r16, 2026-11-25 19:00, read-only)
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r16-run-20261125-190019\ (start with
run-sheet-evidence.txt: step-2 tail and timeline; capture.log full serial; pstore\).
Step 1 (s2idle 15 s) PASS, plan alarm fired. Step 2 (deep 15 s): `deep allowed`, PMIC wake arm #2,
`s3c2410-wdt: suspend: kept armed, timeout 60 s`, `RC0 suspend-noirq power-off (DHD request 1)`, then
`sleep: deep refused: cal_pm_enter(8) -5 (GRP2 en=0xff INFORM0=0x4 0x610=0xd00f6e7e): undone`,
`PM: System core suspend callback ... failed.`, `Enabling non-boot CPUs ...` = LAST console line.
No new pstore panic record. Lineage booted ~82 s after the deep entry: consistent with the armed
60 s CL0 watchdog resetting a hung system (rst_stat 0x20000000; does not separate causes). First
cal_pm_enter refusal in any sleepu run (r12 was the only other run reaching deep: `aborted`).
Earlier relevant runs: ..\int16-sleepu-r12-run-20261123-225751\, ..\int16-sleepu-r15-run-20261125-170551\.

## Code
Kernel: branch sleepu-r16 at 64e45fa5b (= Wi-Fi round 13 94fea6bc2 + 15 s trial plan).
drivers/soc/samsung/exynos9810-pm.c (step 20 cal_pm_enter_unarmed ~:978-1004, undo path),
drivers/soc/samsung/exynos9810-sleep.c (deep policy, `deep refused` line), the CAL/flexpmu code
they call, the CPU hotplug/PSCI path used by `Enabling non-boot CPUs` (secondary CPU bring-up after
a failed syscore suspend: what state do the non-boot CPUs' power domains / PMU CPU config / GRP2
wakeup enables / INFORM0 / 0x610 end up in after the undo?), and the 4.9 reference
/root/crownlte-hid-kernel (exynos-pm / flexpmu / cal-if / PSCI suspend path) for how 4.9 handles a
refused/early-wakeup cal_pm_enter (cal_pm_earlywakeup, exynos_prepare_sys_powerdown failure).
Design notes in the tree may help (grep Documentation/crownlte for sleep/deep).

## Deliverables
1. Root cause of the -5 refusal (what returns -5, which condition: GRP2 en=0xff? pending wakeup?
   INFORM0=0x4? 0x610 value?), with code refs; say whether it is a legitimate "wakeup pending,
   abort" (then it must abort cleanly) or a bug.
2. Root cause (or best-evidence hypothesis with ranked alternatives) of the hang after
   `Enabling non-boot CPUs`, with code refs; compare with 4.9.
3. A fix so any refused deep entry unwinds to a working system (non-boot CPUs back online, no hang),
   plus extra log lines that pinpoint progress through the undo and CPU bring-up (so a future hang
   shows where it stopped). Keep trial-only behaviour trial-gated; the undo fix applies to daily.
4. Host test or model for the undo state machine if feasible; build Image (and DTB if touched);
   W=1 clean for touched files.

## Report (under 35 lines)
Commits, the two root causes with evidence, the fix, new log lines, tests, Image sha256, what the
next phone run should show.
