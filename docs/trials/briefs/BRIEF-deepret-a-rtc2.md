# Brief: deepret-a add-on: trial-only SoC RTC as a backup wake (before Sol review)

Same worktree, out dirs and rules as BRIEF-deep-noreturn.md: /mnt/ssd/r13-sol, branch deepret-a (HEAD
c378be8e6), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type
`adb`; no stray files in the worktree. No PMIC/charger/firmware/NVM writes.

## Why
r25 is ATTENDED (the owner must be present), so it must answer as much as possible in one run. Your
proposal: the SoC RTC (rtc@141E0000, SPI 31, WAKEUP_MASK 0x610 bit 1) as a second wake input. Add it as
a TRIAL-ONLY backup, gated exactly like wakewin-a's trial mask (only the sleepu trial plan can enable it;
the daily DT cannot):
- On each plan deep cycle, arm the SoC RTC alarm at +20 s (5 s after the PMIC RTC's +15 s), so the
  PMIC/EINT wake is still tested first; unmask 0x610 bit 1 for that cycle through the existing mask
  write path; restore the saved 0x610 value and disarm the SoC RTC alarm on every path (resume, abort,
  error), with checked write + read-back and one MISMATCH line, as 788114c85 does.
- Crumbs/notes must show which wake ended the sleep (WAKEUP_STAT bit 0 vs bit 1, `dt` ~15 s vs ~20 s).
- State the SoC RTC driver status on 6.12 (is rtc@141E0000 bound? its clock in SYS_SLEEP per 4.9; any
  conflict with the PMIC RTC as the system RTC); if arming it needs anything beyond the RTC block's own
  registers and the existing PMU mask path, or the block is not usable, say so and do NOT implement it.
- sleep-1.md 26: add the reading (sleeps ~15 s = PMIC wake OK; ~20 s with bit 1 = PMIC/EINT wake path
  dead but resume OK; dark = resume dies or SYS_SLEEP wake broken entirely; crumbs decide).
Tests: trial gate cases (daily DT cannot enable; restore on every path), sleep suite, mutants; W=1;
Image rebuilt. Report (under 12 lines): commit, file:line, SoC RTC status, tests, Image sha256.
