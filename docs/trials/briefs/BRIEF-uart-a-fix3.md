# Brief: uart-a fix round 3 (Sol R2: CHANGES)

Same worktree, out dir and rules as BRIEF-uart-a-fix2.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
91eaecfe6), out /mnt/ssd/r13-sol-out; new commit(s); Opus trailer; no push; no phone; never type `adb`.
Sol R2 found no healthy read-back mismatch (CON/PUD/DRV/CON_PDN/PUD_PDN compared over pin fields, DAT and
EINT excluded). Fix:

1. HIGH FAULT — pinctrl-samsung.c:1452 (test e9810-pad-restore-test.c:475): a lost DAT write can leave an
   output pin (e.g. WL_REG_ON) low while the restore reports success, retention is released and the
   later resume_early pad restore is skipped. Direction: after the restore, compare DAT only for pins
   whose restored CON function is GPIO output, rewrite up to 3 times. A mismatch that remains must NOT
   cause a restart (an output pin pulled by the board could read back differently on a healthy phone):
   log one line (bank, pin mask, no other data), count it, and do NOT skip the resume_early restore for
   that bank in this cycle. Tests: lost DAT write, persistent output mismatch, input pins ignored.
2. MED FAULT — exynos9810-diagnostic-restart.c:738, exynos9810-sleep.c:1174, arch/arm64/kernel/process.c:130:
   preflight passes with SWRESET CPU-reset inhibit bits set and CL0 disabled/unavailable; a failed reset
   then halts in machine_restart() and the panic fallback is unreachable -> dark phone. Direction:
   (a) the `.prepare` restart-route check also requires the reset-inhibit bits clear and CL0 present and
   usable; else refuse deep (`no-restart-route`); (b) before calling the restart on a failed pad restore,
   arm CL0 as a short backstop (proven counting, as the trial recovery does) so a reset that does not
   happen still ends in a CL0 reset. Tests for both.
3. LOW NORMAL — pcie-exynos9810.c:1744: the one-shot pin line can be used up by an early PSCI return or a
   cycle with RC0 down. Print it at the first actual deep link-training attempt, once per deep cycle.
4. LOW — sleep-1.md:1653: the recovery timeline says a 15 s watch budget; the trial DT has 60 s. Fix.
Tests, W=1 on changed objects, Image rebuilt. Report (under 15 lines): commits, file:line per item,
tests, Image sha256.
