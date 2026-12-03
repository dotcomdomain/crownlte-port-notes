# Brief: wakeclr-a add-on: match 4.9's USI stop value (before Sol review)

Same worktree, out dirs and rules as BRIEF-deep-stale-wakestat.md: /mnt/ssd/r13-sol, branch wakeclr-a
(HEAD 1b3d82716), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never
type `adb`; no stray files in the worktree.

## Why
Lead decision: r23 should not need another round to name a live source. 4.9 leaves USI_OPTION at 0x4 at
entry; our deep stop writes 0x5 (bit 0 kept). Match 4.9 in the same deep-only, 9810-only, non-console
stop path (exynos-usi.c suspend_noirq): write what 4.9's exynos_usi_stop() writes (cite K49 file:line
for the exact value and bit meanings), read USI_OPTION back once and include it in the existing
`UART deep suspend:` line or one new bounded line per deep entry. Resume restores 0x3 as now. If 4.9's
value differs per mode or the bit-0 meaning makes this unsafe (e.g. it is a reset/enable bit for the
block), say so and do NOT change it; report why.

Tests: the UART ops test cases that check the stop value updated to the 4.9 value (state the old and new
expectation), sleep suite, mutants for the new value; W=1 on exynos-usi.o; Image rebuilt. sleep-1.md 24:
add it (what r23 shows for each class with this change). Report (under 10 lines): commit, file:line, K49
citation, tests, Image sha256.
