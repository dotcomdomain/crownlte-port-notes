# Brief: uart-a UART fix round 3 (Sol R6: CHANGES, three NORMAL items first)

Same worktree, out dir and rules as BRIEF-uart-a-uart-fix2.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
828f37b6e), out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type `adb`.
Keep the change small and local: each round so far added surface. Prefer removing complexity over
adding it where a simpler rule closes the finding.

1. HIGH NORMAL — samsung_tty.c:2476: dev_warn() under port->lock when CTS holds TX past the drain
   deadline can flush a serial console that takes the same lock -> deadlock. Never print with port->lock
   held: record, unlock, then print. Check every new print in this driver for the same pattern.
2. MED NORMAL — samsung_tty.c:2472: the drain waits for FIFO empty only; the last frame in the shifter is
   cut by deep. Wait for transmitter empty (UTRSTAT TX-empty incl. shifter) within the same bound; fix the
   host model so FIFO empty != transmitter empty.
3. MED NORMAL — samsung_tty.c:2524: a console with no_console_suspend drops s2idle output between the
   noirq save and restore although its clocks stay on and nothing was reset. The "restore pending" gate
   must only block MMIO when the context was really lost (a deep SYS_SLEEP cycle happened) or clocks are
   off; s2idle must behave as before. Test with a console port across s2idle and deep.
4. HIGH FAULT — samsung_tty.c:1093: a stuck RXD with a little real RX work per 1000 entries keeps genirq
   from ever disabling it. Add a per-port rate guard: count handler entries per second; above a bound
   well over the port's possible real rate (derive it from baud and FIFO trigger level; state the number),
   mask all sources, log after unlock, and fail the port (-EIO hangup, as fail_live does). Test: real
   traffic at max baud stays under the bound; a stuck RXD with partial work is stopped within 1-2 s.
5. MED FAULT — samsung_tty.c:2515: a second suspend after a failed restore overwrites the saved context;
   a later open can succeed with UFCON wrong. A failed port must not re-save; reopen must fully reinit
   (set_termios + FIFO config) and verify, or fail -EIO. Test.
6. LOW — sleep-1.md:2037: the r20 snapshot cannot tell a reset value from a wrapper-release pulse; say so.
Tests (all UART suites, pad-restore, sleep, watch, eint), W=1 on changed objects, Image rebuilt. Report
(under 15 lines): commits, file:line per item, tests, Image sha256.
