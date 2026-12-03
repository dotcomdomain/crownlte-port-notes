# Brief: deep-sleep resume hangs in device resume (r17) — diagnose, fix, and make the next trial self-recovering

## Evidence (r17, 2026-11-25 21:45, read-only)
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r17-run-20261125-214504\ (run-sheet-evidence.txt,
capture.log = USB serial up to the deep entry, pstore\pmsg-ramoops-0 = the trial's console tail read by
Lineage after a forced restart; last_kmsg.txt is 4.9's own log, not the trial's). Kernel: branch deep-b
f3eb3d09c (PROVENANCE in ..\int16-sleepu-r17\).
- Step 1 (s2idle 15 s) PASS. Step 2: `deep request: deep allowed`, `PM: suspend entry (deep)`, USB drops
  (expected). Phone stayed dark ~1 h; no watchdog reset; a short Power press did not wake it; owner
  forced a restart.
- The trial console tail shows the kernel ALIVE until ~3940 s uptime, printing every 24 s:
  `watchdog: BUG: soft lockup - CPU#0 stuck for 3311s! [kworker/u32:15:4141]`, Workqueue
  async async_run_entry_fn, pc schedule_timeout+0xf8, trace: schedule_timeout <- wait_for_common <-
  wait_for_completion <- dpm_wait <- dpm_wait_for_superior <- device_resume <- async_resume.
  So the deep entry and the firmware return worked; system resume then hung waiting for a parent or
  supplier device's resume, and CPU0 soft-locked from ~461 s. The start of the hang is not in the 16 KB
  console zone. The CL0 watchdog (kept armed in suspend, 60 s) never reset the phone.
- Earlier: r16 (deep refused, hang at `Enabling non-boot CPUs`, WDT reset in ~82 s); r12 (deep aborted).

## Code
Kernel branch deep-b at f3eb3d09c (repo shared by the worktrees). Drivers that power off only in deep
(SYS_SLEEP) and not in s2idle are prime suspects: PCIe RC + DHD (Wi-Fi), UFS, the CL0 watchdog,
USB/dwc3, PMIC/ACPM, clocks/power domains, pinctrl, display. The 4.9 reference
/root/crownlte-hid-kernel shows the vendor resume order. Docs: Documentation/crownlte/sleep-1.md.

## Deliverables
1. Diagnosis: the most likely blocking device(s) and why (code paths: whose resume can wait forever
   after SYS_SLEEP, which parent/supplier links exist; why a soft lockup on CPU0 rather than a plain
   sleep in wait_for_completion; why the watchdog did not fire — is its resume behind the blocked
   chain or was it never restarted after SYS_SLEEP?). Ranked hypotheses with code refs; say what
   evidence the next run must capture to decide.
2. Make the next trial self-recovering and informative (trial-only, trial DT/bootargs or
   trial-gated code): a stuck resume must end in a panic that stores the log and reboots on its own
   (e.g. softlockup_panic=1, hung_task_panic, a resume watchdog / dpm_watchdog
   (CONFIG_DPM_WATCHDOG) with a timeout, bootargs panic=N already present), plus per-device resume
   progress logging for deep cycles only (initcall_debug-style timing or pm_print_times, kept within
   the log budget) and a larger ramoops console/dmesg zone if the reserved region allows. Make sure
   the panic path writes the dmesg dump to pstore (ramoops record sizes) and that the shim/RECOVERY
   flow returns to Lineage after a panic reboot.
3. If the diagnosis finds a concrete bug (e.g. a resume ordering problem, a missing clock/power-domain
   restore, a driver that waits on an interrupt that cannot arrive after SYS_SLEEP), fix it (daily
   code). If not certain, do not guess-fix: deliver 2 and the diagnosis.
4. Host tests where feasible; build Image and trial DTB in your out dir; W=1 clean for touched files.
   Report config option changes explicitly (the trial config is crownlte-int14.config; config changes
   need a justification).

## Report (under 35 lines)
Commits, ranked diagnosis with code refs, fix (if any), self-recovery mechanism and its expected
timeline (stall -> panic -> reboot -> Lineage), new log lines, config/DT changes, tests, Image and
DTB sha256.
