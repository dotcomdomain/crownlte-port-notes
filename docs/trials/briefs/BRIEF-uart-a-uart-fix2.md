# Brief: uart-a UART fix round 2 (Sol R5: CHANGES)

Same worktree, out dir and rules as BRIEF-uart-a-r19-uart.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
b9941d933), out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type `adb`.

1. HIGH FAULT — samsung_tty.c:1322, :995: if RXD or TXD survives the final clear, startup still calls
   request_irq(), and the handler claims every repeat with no FIFO work, so genirq can never stop a
   storm. Fix both: (a) a pending bit that will not clear before request_irq -> the port fails (-EIO)
   without request_irq; (b) the handler returns IRQ_NONE when an entry did no RX/TX work (no byte
   moved, no TX progress, nothing acked that was real), so a stuck source is disabled by genirq. Prove
   with tests that real RX/TX (including an RX timeout entry with the FIFO already drained by the
   previous entry, and TX-empty with nothing to send) never gets near genirq's unhandled threshold in
   normal traffic.
2. HIGH FAULT — samsung_tty.c:1423, serial_core.c:2510: if the UART bus clock fails to enable, serial
   core calls set_mctrl() before the startup retry rejects the port -> unclocked MMIO. Fix: every uart_ops
   callback that touches MMIO checks a per-port "context valid and clocked" state and does nothing
   (or returns safe values) when it is not; set before any core callback can run. Test.
3. MED FAULT — samsung_tty.c:2317, serial_core.c:2467: a wake-enabled tty skips startup, so a failed
   restore never reaches the -EIO path, and its regular-resume retry writes registers without
   port->lock after IRQ delivery resumed. Fix: retry under port->lock with the port's IRQ masked; on
   failure, mask everything and fail the tty (hang up / -EIO) the same as the non-wake path. Test.
4. MED NORMAL — serial_core.c:2387, e9810-uart-startup-test.py:347: a wake-enabled tty skips the TX drain
   before suspend; bytes in the hardware FIFO are lost when SYS_SLEEP resets the UART. Fix: for the
   crownlte port, drain the TX FIFO (bounded wait, then log if not empty) before a deep suspend even when
   wake-enabled. Test with bytes in the FIFO.
5. Doc — sleep-1.md:1979: section 21 says UCON resets to 0 (RX and its error IRQ disabled), which does not
   explain when an ERROR latch would set. Say honestly that the latching source is unknown, list the
   candidates, and that the r20 register line decides.
Tests (both UART suites, pad-restore, sleep, watch, eint), W=1 on changed objects, Image rebuilt. Report
(under 15 lines): commits, file:line per item, tests, Image sha256.
