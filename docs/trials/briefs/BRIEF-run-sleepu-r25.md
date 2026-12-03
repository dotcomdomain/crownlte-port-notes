# Runner brief: phone trial int16-sleepu-r25 (one run, ATTENDED: owner nearby and said "go")

You run ONE reversible RECOVERY trial on the owner's Galaxy Note9 (serial <SERIAL> ONLY;
never touch emulator-5554 or any other device) and report the evidence. The owner plugged the phone
into the PC on the direct cable and said "now you can run whatever needs to be run on it", then left.

## Read first
- C:\Users\Patrick\tools\trial-romram-20261104\RUN-SHEET-sleepu-r12.md (the whole procedure, greps,
  verdicts, "If the phone hangs" section). Use it exactly, with the r15 substitutions below.
- C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25\PROVENANCE.txt (r25 expectations; also ..\int16-sleepu-r24\PROVENANCE.txt), new r15
  lines that must not appear) and ..\int16-sleepu-r14\PROVENANCE.txt (r14 expectations it inherits).
- The previous run's evidence layout as an example:
  C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r12-run-20261123-225751\.

## Substitutions for r15
- Pack dir: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25 (verify its SHA256SUMS and
  that recovery.img is 02ae805db302f73741581ae8cdc6dd19063dd0e8d56d94c39cb755c99f53ef8a first).
- Command (installed harness 18f, unchanged): as in the run sheet line 184 with the r15 dir, and
  EXPECT_IMG_SHA256=02ae805db302f73741581ae8cdc6dd19063dd0e8d56d94c39cb755c99f53ef8a plus the
  EXPECT_CAP_SHA256 the run sheet/PROVENANCE give for romram-capture.ps1 (check the full value
  against the capture script's actual sha256; if it does not match, stop and report).
  RETURN_SECS=600, capture 470 s, romram-sleepu.ps1 as the run sheet says.
- Evidence dir: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25-run-<yyyymmdd-hhmmss>\
  with the same files as the r12 run dir, incl. run-sheet-evidence.txt.

## Preconditions (check read-only right before starting; if any fails, do not start, report)
adb shows the phone as `device`; `dumpsys power` mWakefulness=Asleep; USB powered: true; battery
level >= 30%; no call (mCallState=0); RECOVERY currently 8763860c (the harness preflight checks it).

## Rules
- Only the harness touches RECOVERY; no other partition writes; no fastboot/Odin; no PMIC/charger/
  firmware/NVM writes. Never print MACs, IMEI, serial-number-like IDs beyond the given adb serial,
  calibration, EFS/NV content or phone numbers (hashes only).
- No adb calls of your own while the harness wrapper is running.
- Long run: start run-trial.sh detached (nohup, as the harness lessons say) and wait on its process
  and output events, not fixed sleeps.
- Kill only by listed PID, never pkill.
- If the phone does not come back within RETURN_SECS, or the harness reports a hang: do NOT improvise
  writes. Follow only the read-only/normal-reboot parts of "If the phone hangs" that need no button
  press. If a button press (Power + Volume Down) is needed, STOP and report at once with the exact
  state, so the lead can alert the owner. After a hang and return, pull /sys/fs/pstore first (as the
  PROVENANCE says) before anything else.
- The run ends only when the phone is back on Lineage with RECOVERY restored to 8763860c and
  verified (the harness prints it) and the journal/status is clear.

## Report (under 40 lines)
Start/end times, harness rc, RECOVERY verify line, per-window sleep lines (want/got, suspended ms,
wake irq), PCIe/Wi-Fi lines vs the PROVENANCE expectations (each expected line present/absent),
any of the four "must NOT appear" r15 lines, UFS expectations, SError/abort/panic lines, wlan0 state
after the last wake, verdict per the run sheet, evidence dir path, battery at end.

## r16 specifics
- The owner authorized runs while asleep ("worst case it hangs and you cant run more tests until im
  up"). On a hang: stop and report; do not attempt anything needing a button press.
- PROVENANCE (int16-sleepu-r17\PROVENANCE.txt) lists r16's expectations: 15 s plan steps, the plan
  alarm should now fire (`fired 1`), s2idle PASS expected, deep expected INCONCLUSIVE
  (watchdog-not-tested), plus ~30 new fault-path lines from Wi-Fi rounds 8-13 that must NOT appear.
  Report each explicitly. The r15 runner sheet's per-window table format is good; reuse it.
- Compare against r15 (int16-sleepu-r15-run-20261125-170551) where useful.

## r17 specifics (override the r16 specifics above where they differ)
- The owner is awake and nearby this time but did not ask to be present; same authorization.
- r17 = r16 + the deep-refusal fix. PROVENANCE (int16-sleepu-r17\PROVENANCE.txt) lists the exact
  expected step-2 lines (deep: CPU_SUSPEND ... INFORM=0x4, per-CPU thaw/psci CPU_ON lines,
  `thaw: done, 8 of 8 CPUs online`, deep cycle outcome) and the hang signatures (F4/F5/F11/F12) with
  which last line pinpoints them. Report the step-2 line sequence verbatim (only those lines) and,
  on a hang, the last 30 pstore/pmsg lines before it.
- Compare with r16 (int16-sleepu-r16-run-20261125-190019).

## r18 specifics (override everything above where they differ)
- The owner is NEARBY and said "go" (2026-11-26). The lead checked just now: device, Asleep, USB
  powered, level 100, mCallState=0. Re-check them yourself read-only right before starting.
- r18 = r17 + the TRIAL-ONLY sleep watch, CL0 recovery and checked-SWRESET return. The whole r18
  expectation list (healthy (a), stall routes (b), the new must-NOT-appear list, what to pull) is in
  int16-sleepu-r18\PROVENANCE.txt. Report each expected/must-not line explicitly.
- Healthy: report the step-2 deep line sequence verbatim (deep + thaw + "sleep watch: deep cycle N"
  phase lines + the cycle summary line) and the plan verdict line.
- If the phone goes dark: expected automatic return to Lineage within ~2-3 min (soft lockup ~20-24 s
  + 30 s SWRESET, or watch 60 s + 30 s, or CL0 80 s). Wait the harness RETURN_SECS (600 s). If it
  returns by itself: let the harness restore RECOVERY, then pull /sys/fs/pstore FIRST (dmesg-ramoops-0
  raw deflate via zlib.decompressobj(-15); pmsg-ramoops-0) into the evidence dir and report the
  deciding lines verbatim: the "sleep watch: cpu<n> ... HPPIR ..." line(s), "GIC SPIs pending+enabled",
  "GIC SPIs active", the STUCK/"panic inside" line, "in flight:", the CL0/SWRESET lines, and the last 30
  pstore lines before the panic. Say how many seconds the phone was dark (from the harness log).
- If it is NOT back by RETURN_SECS, or a button press is needed: STOP at once and report the exact
  state; the lead will tell the owner to force-restart (Power + Volume Down). No adb of your own while
  the harness runs.
- Compare with r17 (int16-sleepu-r17-run-20261125-214504).

## r19 specifics (override everything above where they differ)
- r19 = r18 + the deep-resume GPIO pad restore before the pad retention release (sleep-1.md section 20).
  PROVENANCE int16-sleepu-r19\PROVENANCE.txt has the full expected / must-not list. Report each
  explicitly, especially: the "GPIO pads restored before the CAL exit ... 17 of 17 banks" line with its
  counts; any "GPIO outputs' DAT after the pad retention release" line; the "RC0 deep resume pins:" line
  verbatim; RC0 resume-noirq link up or the failure lines; "nobody cared"; the watch's deep cycle 2
  summary; the plan's step 2 line and "trial plan: done"; Bluetooth state after the deep cycle if
  visible; any refusal/restart/backstop line.
- If the deep cycle completes: report the whole step-2 line sequence (deep, pads, thaw, RC0, watch
  phase/summary lines, plan line) verbatim, only those lines.
- If it stalls or restarts: same as r18 (wait RETURN_SECS, pstore first, deciding lines verbatim).
- Compare with r18 (int16-sleepu-r18-run-20261126-092728).

## r20 specifics (override everything above where they differ)
- r20 = r19 + the BT UART resume fix (sleep-1.md section 21, simplified in 21.8). PROVENANCE
  int16-sleepu-r20\PROVENANCE.txt has the expected / must-not list. Report each explicitly, especially:
  the UART startup register line(s) for 10840000.serial verbatim (registers before the clear, then
  UINTP/UINTSP after it); any -EIO / read-back failure line; IRQ 80 count if visible; whether the deep
  cycle completes (watch deep cycle 2 summary, plan step 2 line, `trial plan: done`); r19's RC0 pin
  line + link up; no `nobody cared`; Bluetooth state after the deep cycle (BT on before the run: is it
  still ON and responsive afterwards - read-only checks only, after the harness ends).
- Same stall/restart handling as r19. Compare with r19 (int16-sleepu-r19-run-20261126-121849).

## r21 specifics (override everything above where they differ)
- r21 = r20 + the codec reset pin sleep state (gpg1-0 PDN hog) + a codec IRQ line per deep resume
  (sleep-1.md section 22). PROVENANCE int16-sleepu-r21\PROVENANCE.txt has the expected / must-not list.
  Report each explicitly, especially: the codec line after each deep cycle verbatim (BOOT_DONE clear or
  set, irq 109 enabled); any `nobody cared` / `Disabling IRQ`; per deep try: suspended ms, wake irq,
  WAKEUP_STAT (bit 31 again?), RETRY reasons; whether the plan reaches step 2's verdict and `trial plan:
  done`; the pad line's bank counts (5 -> 4 expected); r20's UART line and r19's RC0 pin/link lines.
- After the harness ends (read-only): Bluetooth state, Wi-Fi state, and whether audio/jack still work is
  NOT testable by you - just report the madera/codec lines from the post-run dmesg if any.
- Same stall/restart handling as r20. Compare with r20 (int16-sleepu-r20-run-20261126-144748).

## r22 specifics (override everything above where they differ)
- UNATTENDED: the owner said (2026-11-26) to run reasonably safe trials without asking and to be
  notified only if a forced restart is needed. The lead checked the preconditions just before launch;
  re-check them yourself read-only right before starting. If a button press is needed: STOP and report
  at once (the lead notifies the owner).
- r22 = r21 + the BT UART USI clock request stopped and UCON IRQ modes cleared for a deep suspend
  (non-console ports, 9810 only), the WAKEUP_STAT2 decode, and a pre-entry line (sleep-1.md section 23).
  PROVENANCE int16-sleepu-r22\PROVENANCE.txt has the expected / must-not list. Report each explicitly,
  especially, per deep try: the "deep: before the entry:" line verbatim (WAKEUP_STAT/EINT_PEND before the
  call: 0/0 or already set?), the "UART deep suspend: UCON" line, suspended ms, wake irq (want 84
  s2mps18-irq near the alarm), WAKEUP_STAT and its decode incl. any "have no Linux IRQ" line, RETRY
  reasons; the plan's step-2 verdict and `trial plan: done`; after resume: the USI option back to
  00000003 if logged, r20's UART lines, r21's codec line, pads 17/17, RC0 link, thaw 8/8, watch summary.
- This may be the first deep cycle that really sleeps 15 s: if it stalls or goes dark, same handling as
  r18-r21 (wait RETURN_SECS, pstore first, deciding lines verbatim, dark seconds).
- After the harness ends (read-only): Bluetooth state (on and responsive?), Wi-Fi state, battery.
- Compare with r21 (int16-sleepu-r21-run-20261126-203209).

## r23 specifics (override everything above where they differ)
- UNATTENDED as r22 (same rule: stop and report at once if a button press is needed).
- r23 = r22 + the wake status clear at .prepare_late (deep only) and the deep USI stop writing 0x4 as
  4.9 (sleep-1.md section 24). PROVENANCE int16-sleepu-r23\PROVENANCE.txt has the expected / must-not
  list and the reading table (24.7). Report each explicitly, especially, per deep try verbatim: the
  prepare_late clear line (values before/after), the "USI deep stop: USI_OPTION ... read back" line, the
  "UART deep suspend: UCON" line, the "deep: before the entry:" line (0/0 = stale latch removed;
  non-zero = re-latched = live source: which bits), suspended ms, wake irq (want 84 s2mps18-irq near the
  alarm), WAKEUP_STAT + decode, RETRY reasons; the plan's step-2 verdict and `trial plan: done`; after
  resume: USI option back to 00000003, r20 UART lines, r21 codec line, pads, RC0 link, thaw 8/8, watch.
- If deep really sleeps 15 s for the first time and anything stalls or goes dark: same handling as
  r18-r22 (wait RETURN_SECS, pstore first, deciding lines verbatim, dark seconds).
- After the harness ends (read-only): Bluetooth state, Wi-Fi state, battery.
- Compare with r22 (int16-sleepu-r22-run-20261126-220045).

## r24 specifics (override everything above where they differ)
- UNATTENDED as r22/r23 (stop and report at once if a button press is needed).
- r24 = r23 + the DAILY BT_WAKE fix (BT_WAKE low at .suspend_noirq, high at .resume_noirq, deep only),
  the entry-window instrumentation (one line per deep cycle from .wake listing where the wake status
  changed, plus BT UART pads / host wake at the call), and the TRIAL-ONLY 0x644 |= 0x18 mask on the
  plan's deep retry (try 2) only (sleep-1.md section 25; outcome table 25.8). PROVENANCE
  int16-sleepu-r24\PROVENANCE.txt has the expected / must-not list. Report each explicitly, especially,
  per deep try verbatim: the BT_WAKE line, the UART stop line, the USI stop line, the .prepare_late
  clear line, the window line (at which step bit 3 / bit 31 first appear, or none), the "deep: before
  the entry:" line, the TRIAL ONLY mask lines (try 2; any MISMATCH), suspended ms, wake irq (want 84
  s2mps18-irq near the alarm), WAKEUP_STAT + decode, plan verdict per step and `trial plan: done`;
  after resume: USI option 00000003, r20 UART lines, r21 codec line, pads, RC0 link, thaw 8/8, watch.
  Classify the result against 25.8's table.
- A deep cycle that really sleeps 15 s gives `INCONCLUSIVE: watchdog-not-tested` by design; duration
  and wake irq answer the question.
- If anything stalls or goes dark: same handling as r18-r23 (wait RETURN_SECS, pstore first, deciding
  lines verbatim, dark seconds).
- After the harness ends (read-only): Bluetooth state (enabled/ON), Wi-Fi state, battery.
- Compare with r23 (int16-sleepu-r23-run-20261126-230939).

## r25 specifics (override everything above where they differ)
- ATTENDED: the owner is near the phone and said "go". r24 showed that a real SYS_SLEEP can stay dark
  with no automatic return. If the phone does not return by RETURN_SECS: STOP and report at once with
  the exact state (the lead asks the owner for a short Power tap, then Power + Volume Down). Do NOT wait
  for anything else.
- After ANY forced restart, before anything else: pull /sys/fs/pstore (pmsg-ramoops-0 holds the crumbs;
  dmesg record new or still 8888d05d?) and the PMIC_PWRONSRC line of /proc/last_kmsg; then
  restore-after-hang.sh; then the evidence script.
- r25 = r24 + pstore crumbs per deep cycle (enter, smc, ret, back, pads, cal retry=, dat left= aprtc=,
  tick, wdt, sys, done ...), the deep resume order as 4.9 (CAL exit right after the firmware returns,
  then the CL0 re-arm), and the TRIAL-ONLY AP RTC backup wake at +20 s (sleep-1.md section 26).
  PROVENANCE int16-sleepu-r25\PROVENANCE.txt has the expected / must-not lists, the crumb reading tables
  and the "Reading caveats (Sol R4)" block - apply those caveats. Report, per deep try: the full crumb
  sequence verbatim (from serial if it resumed, else from pmsg), the last crumb, suspended ms and the AP
  RTC ticks (convert only at ticcksel=4), WAKEUP_STAT bits from `back`, the PMIC `RTC alarm 0 interrupt
  after PMIC wake arm #N` line with its timestamp, the wdt deep_return note, the AP RTC TRIAL ONLY lines,
  thaw/watch lines, and the classification per the reading tables.
- Compare with r24 (int16-sleepu-r24-run-20261127-002516).
