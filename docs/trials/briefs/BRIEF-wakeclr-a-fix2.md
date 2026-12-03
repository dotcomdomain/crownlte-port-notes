# Brief: wakeclr-a fix round 2 (Sol R1: CHANGES - the clear must not be able to erase a real wake)

Same worktree, out dirs and rules as BRIEF-deep-stale-wakestat.md: /mnt/ssd/r13-sol, branch wakeclr-a
(HEAD 4d64632e5), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never
type `adb`; no stray files in the worktree. Keep it small.

## Finding
HIGH NORMAL exynos9810-sleep.c:1180/:1289: the clear in e9s_enter() runs after the last
pm_wakeup_pending() check with CPU IRQs off; a power-key (or other) wake edge latched in WAKEUP_STAT in
that window is erased, and the phone can sleep through the press.
LOW exynos9810-sleep.c:1193: the 100 us settle always runs with IRQs off; the read-back labels claim more
than one sample shows.

## Lead decision
Move the clear EARLIER, to a point where wake IRQs are still deliverable, and do no status writes at all
in e9s_enter():
- Clear WAKEUP_STAT/WAKEUP_STAT2 (same write-0 + write-back method) in the sleep driver's
  platform_suspend_ops .prepare_late (or the latest equivalent hook that runs AFTER dpm_suspend_noirq -
  so after the USI deep stop - and BEFORE CPU IRQs are disabled and before the final
  pm_wakeup_pending() check), only for a deep (SYS_SLEEP) suspend. Verify that ordering in the 6.12
  kernel/power/suspend.c sources and cite it. Argue in the commit why no real wake can be lost: an edge
  after the clear either raises its wake-enabled IRQ (pm_system_wakeup -> the final check aborts) or
  latches after CPU IRQs are off with nothing erasing it. Name any wake source that has no wake-enabled
  Linux IRQ and could only be seen by the PMU latch (if one exists, say how it is still safe).
- Remove the 100 us settle and the post-clear read-back from e9s_enter(); the existing "deep: before
  the entry:" line (read-only, right before the call) is the read-back. Log the clear itself once per
  deep suspend from the hook (values before, after the write(s)), bounded, no IRQ-off delay.
- Update sleep-1.md 24 (24.7 reading table: before-entry status 0 = stale latch removed; non-zero =
  re-latched between the hook and the call = live source; say what each means and what it cannot show).
- Keep the USI 0x4 change as is.
Tests: sleep suite (move/adjust the clear tests; add one that a wake IRQ after the clear aborts via the
final check if the host model allows), mutants, W=1 on changed objects, Image rebuilt. Report (under 12
lines): commits, file:line, suspend.c ordering citation, tests, Image sha256.
