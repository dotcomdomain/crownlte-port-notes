# Brief: wake31-a fix round 3 (Sol R2: CHANGES; console items + one LOW)

Same worktree, out dir and rules as BRIEF-wake31-a-fix2.md: /mnt/ssd/r13-sol, branch wake31-a (HEAD
4784a38e4), Image out /mnt/ssd/r13-sol-out, DTB /mnt/ssd/wake31-a-out; new commit(s), Opus trailer; no
push; no phone; never type `adb`; no stray files in the worktree.

## Lead decision (keep it small; no new locking layers)
Both console findings exist only for a UART console, which crownlte does not have. Do not add locking
around the console path. Instead: a port that is a console (uart_console(port) or equivalent) is left
exactly as before round 1 in a deep suspend: no UINTM/UCON change in the UART driver AND no wrapper stop
for its USI. Document in sleep-1.md 23: on a board with a UART console, deep may still be woken at once by
that USI's clock request (known limitation, not crownlte). Pick the simplest correct way for the wrapper
to know its child is a console (e.g. the UART tells the wrapper per suspend, or the wrapper skips when the
UART did not quiesce); state it, and make sure the order and the abort path stay as Sol R2 confirmed.

1. HIGH NORMAL samsung_tty.c:3041 (writer reads UCON before the lock, races the TX-mode clear at :2660,
   unbounded TX-ready loop at :3024): closed by the decision above; show that no console write path can
   see TX mode cleared.
2. MED NORMAL samsung_tty.c:2660 + e9810-uart-ops-test.py:1188: console output kept across deep
   suspend_noirq and abort; restore the test's original expectation (console prints through) and add a
   case: a console port in a deep suspend is untouched and its wrapper not stopped.
3. LOW FAULT exynos9810-sleep.c:1523: raw WAKEUP_STAT2 bits can be dropped by the shared 16-entry note
   buffer. Log unmapped STAT2 bits as ONE aggregated line (mask), not one note per bit.
Tests: sleep suite, UART suites, mutants for the new console skip; W=1 on changed objects; Image rebuilt
(DTB unchanged unless needed; say). Report (under 10 lines): commits, file:line per item, tests, Image
sha256.
