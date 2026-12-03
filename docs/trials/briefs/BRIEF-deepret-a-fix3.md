# Brief: deepret-a fix round 3 (Sol R2: CHANGES - one code item, three reading-table items)

Same worktree, out dirs and rules as BRIEF-deepret-a-fix2.md: /mnt/ssd/r13-sol, branch deepret-a (HEAD
bf13fb7c4), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type
`adb`; no stray files in the worktree (and none loose under /mnt/ssd: keep scratch scripts in a dir you
create and remove, e.g. the earlier /mnt/ssd/fix2-mutants.py - move or delete it). Keep it small.

1. MED FAULT exynos9810-sleep.c:1541-1564 (trial AP RTC): a leftover alarm from a warm reset can match
   after the first INTP sample while its comparator is still enabled, leaving a stale pending bit that
   reads as the new alarm. Before arming: disable the alarm comparator, clear INTP, read back that
   pending is clear (else skip arming + one note), then program and enable.
2. MED NORMAL sleep-1.md:4130,4151,4161: `ret dt` is not elapsed sleep (arm,no-tick-in-suspend in the
   trial DT); use the RTC-backed `suspended` value and valid AP RTC ticks for elapsed time; PASS = ~15 s
   from those, not from dt. If the `back`/crumb can carry an AP RTC tick delta cheaply (only when
   aprtc_apb_off is clear), add it; otherwise say which line gives elapsed time.
3. MED FAULT sleep-1.md:4133-4136: a last `cal` can mean the GPIO DAT retry hung (exynos9810-sleep.c:1817)
   - make the crumb sequence distinguish it (a crumb after the CAL exit returns, before the retry) or
   state both meanings; a last `wdt` with -EIO/-EBUSY means no proven watchdog, so no self-reset is
   predicted - say so.
4. MED FAULT sleep-1.md:4169-4170,4319-4321: bit 1 alone shows the backup woke this attempt, not that the
   PMIC alarm fired or that the EINT path is dead; with both bits set bit 0 may be the owner's Power key.
   Rewrite those rows (correlate with IRQ 84, the PMIC RTC alarm state after resume, and the owner's
   report of which key they pressed).
Tests: AP RTC arming cases (leftover enabled alarm, stale pending, clear fails -> skip), crumb order if
changed, sleep suite and the other suites as fix2; mutants for item 1; W=1; Image rebuilt. Report (under
10 lines): commits, file:line per item, tests, Image sha256.
