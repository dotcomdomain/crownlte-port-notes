# Brief: uart-a fix round 2 (Sol R1: CHANGES)

Same worktree, out dir and rules as BRIEF-deep-uart-storm.md + -ARMS.md arm A: /mnt/ssd/r13-sol,
branch uart-a (HEAD b0d2996be), out /mnt/ssd/r13-sol-out; new commit(s) on top; Opus trailer; no push;
no phone; never type `adb`. /mnt/ssd has ~0.5 GB free. Sol R1 confirmed the CAL/4.9 order and the r18
timing window. Fix:

1. HIGH FAULT — exynos9810-sleep.c:1454, pinctrl-samsung.c:1381: a failed pad restore still reaches
   cal_pm_exit() and normal resume with known-bad pads; a clock-enable error skips every remaining
   controller. Direction: never skip the other controllers (per-controller and per-register retry,
   bounded); if the restore is still incomplete, the phone must not run on with released bad pads.
   Pick the safest option and justify it in sleep-1.md: e.g. keep retention latched for the affected
   group only if CAL allows it, or a logged, orderly restart through the normal restart path (state
   what the restart guard and panic=30 do on the DAILY DT, not only the trial DT). Host tests for the
   clock error and the incomplete restore.
2. MED FAULT — exynos9810-sleep.c:1165: one failed pinctrl probe leaves a positive bank count; an
   incomplete snapshot can pass. Require all four crownlte controllers (FSYS0, FSYS1, PERIC0, PERIC1)
   bound with their expected bank counts (17 in all), else refuse deep (E9810_REF_PADS). Test.
3. MED FAULT — pinctrl-samsung.c:1611, pcie-exynos9810.c:1027,1286: after RC0 link training fails,
   its resume_noirq rollback asserts PERST#; the older suspend_late snapshot restored at resume_early
   can then deassert it with the controller down. Direction: after a complete syscore restore in a
   deep cycle (a newer snapshot, from .enter), the pinctrl driver's own resume_early restore must not
   write those four controllers' banks again; s2idle and the other controllers unchanged. Test.
4. MED NORMAL — sleep-1.md:1449: the PCIe evidence is overstated. RC0's default pinctrl state remuxes
   PERST# to output before link training (pcie-exynos9810.c:1229); WL_REG_ON (gpg0-5) is the strong
   candidate; r18 measured neither pin. Correct the text, and add a one-shot read-only diagnostic for
   r19: at RC0 resume_noirq entry in a deep cycle, log the CON/DAT/PUD of WL_REG_ON and PERST# (pin
   names + values, no other data), so r19 shows the pin state at link training.
5. LOW FAULT — exynos9810-sleep-watch.c:574: the PM task's stack can be skipped when four other
   blocked tasks use the stack quota. Emit the PM task's stack first. Test.
Tests, W=1 on changed objects, Image rebuilt. Update sleep-1.md section 20 (r19 expectations incl. the
new pin line). Report (under 15 lines): commits, file:line per item, tests, Image sha256.
