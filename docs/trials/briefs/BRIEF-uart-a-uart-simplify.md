# Brief: uart-a UART simplify round (lead decision after Sol R7)

Same worktree, out dir and rules as BRIEF-uart-a-uart-fix3.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
897bc98cb), out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type `adb`;
do not create stray files in the worktree.

## Why
Rounds 2-3 added a TX park/drain before deep and a per-port interrupt rate guard. Sol R7's findings are
now mostly IN those additions (console flush spinning under CTS, CTS-held bytes, console refill after the
drain, custom-divisor rate budget, sub-limit storms). The r19 bug needs much less. Lead decision: remove
the two additions and keep a small, mainline-shaped fix; real hardware (r20) decides what else is needed.

## Keep
- 20bc4ea51 (UART context restored and verified before IRQ delivery; stale latches of shut-down ports
  cleared), the clear-pending-before-request_irq with -EIO on failure, the handler acking ERROR/MODEM and
  returning IRQ_NONE when an entry did no work (genirq backstop), the hw_ok clock/context gate with
  context_lost only after a real SYS_SLEEP cycle, wake-enabled locked retry + hangup on failure, failed
  port no re-save, prints never under port->lock, tx_empty including TXE, the r20 register line.
## Remove
- exynos9810_uart_park_tx() and everything that exists only for it (the deep-suspend TX drain path and
  its tests). Wake-enabled ports behave as mainline at suspend. Document in sleep-1.md: bytes a
  wake-enabled port still holds at deep entry can be lost (mainline behaviour; the BT stack's own
  sleep handshake is expected to idle the line first); r20/r21 can measure it if it matters.
- The per-port rate guard (:1115-1162, :1178) and its tests. Document: a stuck source with sparse real
  work is not stopped by genirq; the trial sleep watch/soft lockup route covers it in trials; listed
  as an open item.
## Fix (small)
- MED FAULT samsung_tty.c:1623, :1705, :1707: reopen verifies the defaults then writes the final
  UFCON/UCON without checking them; read back the FINAL values (or fail -EIO).
- LOW sleep-1.md:2337: RX code 3 is 16 bytes in both trees' headers; correct the text, and say the
  8-frame RX timeout minimum is unverified for 9810 (only matters if the guard comes back).
Tests: the UART suites minus the removed cases (keep every remaining case passing), pad-restore, sleep,
watch, eint; W=1 samsung_tty.o; Image rebuilt. sleep-1.md: new 21.8 "simplified", r20 expectations
updated. Report (under 12 lines): commits, net lines removed, tests, Image sha256.
