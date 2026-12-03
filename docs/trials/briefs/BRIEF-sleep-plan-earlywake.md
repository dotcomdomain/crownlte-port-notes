# Brief: make the unattended sleep test reach every step (early RTC wakes), trial-only change

Goal: the next sleep test pack (r16 = Wi-Fi round 11 + this change) must reach a verdict for every
sleep-plan step, including the deep step, within one run, without weakening the evidence.

## Evidence (r15, 2026-11-25 17:06, read-only)
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r15-run-20261125-170551\ (start with
run-sheet-evidence.txt and runner.out; capture.log holds the full log). Summary: three s2idle
attempts at step 1/2 (`want s2idle 45 s`), each a real suspend (20-29 s) woken by
`wake irq 84 s2mps18-irq` = PMIC RTC alarm 0, `fired 0` (the plan's own alarm did not fire),
`RETRY: woken-before-the-alarm`; RTC alarm 0 interrupts at ~112 s, ~202 s, ~293 s (a ~90 s period).
Step 2 (deep 120 s) never ran; PID1 ended `INCONCLUSIVE:no-cycle reason=deadline` (deadline 420 s,
`timer_eintr=3`). Run procedure and verdict rules: ..\RUN-SHEET-sleepu-r12.md; expectations:
..\int16-sleepu-r15\PROVENANCE.txt and ..\int16-sleepu-r14\PROVENANCE.txt.

## Code
- Kernel: branch sleep-r14 at 7324f8757 (gekko /mnt/ssd/r13-sol; that worktree is in use by a
  reviewer: do NOT check out anything there). Trial plan: drivers/soc/samsung/exynos9810-sleep.c
  (~:1140-1360, `samsung,trial-sleep-plan`). Trial DTB source:
  arch/arm64/boot/dts/exynos/exynos9810-crownlte-romram-v23a-int16-sleepu.dts and
  exynos9810-crownlte-trial-sleepu.dtsi.
- PID1 (read-only for this task): gekko /mnt/ssd/int14-tools/romram-src (init.c deadline logic,
  romram-sleep-evidence*.{c,h}).
- Pack method (do not pack): /mnt/ssd/int16-tools/mk15.py, pack-su-r15.sh.

## Task
1. Identify the source of the ~90 s RTC alarm from code and the r15 log (candidates: a charger or
   battery driver polling alarm, e.g. the `charger wdt kick` path in max77705-ro-battery; the PID1
   timer child; an Android AlarmManager wake alarm). State the evidence; say if it would also
   occur on the daily kernel (then it is normal behaviour the test must live with).
2. Implement the smallest change that lets every step produce a verdict in one run of the existing
   harness (capture 470 s, RETURN_SECS 600, PID1 deadline as configured; if a longer PID1 deadline
   or capture is truly needed, do not change PID1: say exactly what and why). Constraints: trial-only
   (trial DTB properties / code paths gated on them; the daily DTB and daily behaviour unchanged);
   the plan's own alarm must still be shown to wake the system at least once per mode; an early wake
   by another alarm must stay visible in the log and must not be scored as the plan alarm. Options
   include step lengths that fit the observed period, arming relative to the other alarm, or scoring
   a real suspend woken by an identified other alarm as its own result. Choose and justify.
3. Update the trial plan's doc comment and any host test for the plan logic; add one if none exists.
4. Build the Image and the trial DTB in your own out dir; W=1 clean for the touched files.

## Report (under 30 lines)
Commit(s), the alarm source and evidence, the chosen change and why, expected new log lines and
verdicts for the next run, test results, Image and DTB sha256, anything PID1 or the run sheet must
change.
