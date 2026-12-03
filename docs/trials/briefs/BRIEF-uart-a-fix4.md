# Brief: uart-a fix round 4 (Sol R3: CHANGES, two FAULT items, same mechanism)

Same worktree, out dir and rules as BRIEF-uart-a-fix3.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
8874f3e57), out /mnt/ssd/r13-sol-out; new commit(s); Opus trailer; no push; no phone; never type `adb`.

1. HIGH FAULT — exynos9810-sleep.c:1556, pcie-exynos9810.c:1753: if the WL_REG_ON DAT write and all three
   retries are lost, retention is released with Wi-Fi off and RC0 trains before resume_early retries.
2. MED FAULT — pinctrl-samsung.c:1878, pcie-exynos9810.c:1029: a DAT mismatch in gpf2 makes resume_early
   replay the whole older suspend_late snapshot after resume_noirq, which can deassert PERST# after RC0's
   failure handler asserted it (the host test even expects a same-bank resume_noirq change overwritten).
Direction (one change for both): move the retry of a remaining output DAT mismatch to syscore, right
after the CAL exit (retention released) and before any device resume: rewrite only the mismatched
output pins' DAT bits from the .enter snapshot (bounded retries), re-check, count. resume_early then does
NOT replay anything for those four controllers after a complete restore, mismatch or not (no whole-bank
replay of the older snapshot; adjust the host test that expects the overwrite). A mismatch that is still
there after the post-release retry: one log line (bank, pin mask), counted in the note, no restart (a
real hardware fault; RC0's own link failure handling then applies, the phone stays up). Document the
residual in sleep-1.md 20.7/20.8. Tests: all writes lost before release but taken after; lost even after;
gpf2 mismatch + RC0 rollback -> PERST# stays asserted; healthy cycle unchanged.
Tests, W=1 on changed objects, Image rebuilt. Report (under 12 lines): commits, file:line, tests, Image
sha256.
