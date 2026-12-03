# Brief: r19 result -> integrate the BT UART resume fix into uart-a

Same worktree, out dir and rules as BRIEF-uart-a-fix4.md: /mnt/ssd/r13-sol, branch uart-a (HEAD
f8a1142e3), out /mnt/ssd/r13-sol-out; new commit(s); no push; no phone; never type `adb`.

## r19 result (evidence: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r19-run-20261126-121849\,
## run-sheet-evidence.txt and pstore\; device data: quote only kernel lines you need)
- The pad restore worked: `RC0 deep resume pins: WL_REG_ON gpg0-5 CON 0x1 DAT 1 PUD 0x0, PERST# gpf2-2 CON
  0x1 DAT 0 PUD 0x1`, RC0 link up after deep, no `nobody cared` (madera clean).
- The BT UART storm remains, now pinned: soft lockup on CPU0 [binder:117_2] with stack
  `_raw_spin_unlock_irqrestore <- request_threaded_irq <- s3c64xx_serial_startup <- uart_resume_port <-
  s3c24xx_serial_resume <- dpm_resume`; `HPPIR 454`, IRQ 80 (hw 454 10840000.serial) +10592647 in ~24 s;
  `in flight: resume samsung-uart 10840000.serial ... 24284 ms`. The storm starts the moment
  request_irq enables the line during the UART's resume startup.
- The other arm (Sol, branch uart-b in /mnt/ssd/pa-sol, read-only for you) diagnosed exactly this side:
  commit 20bc4ea51 "serial: samsung: restore Exynos9810 UART context before IRQ delivery" (samsung_tty.c
  +160, tools/testing/crownlte/e9810-uart-resume-test.py): restores and verifies UART context in noirq
  before IRQ delivery, clears stale pending sources for ports that were shut down, and leaves IRQs with no
  RX/TX pending unclaimed (IRQ_NONE) so genirq can disable a stuck level instead of livelocking.

## Task
1. Using the r19 stack and the 6.12 samsung_tty code, state exactly why the line is asserted at
   request_irq time after deep (which UINTP/UINTSP bit, which UINTM/UCON state after the USI/UART reset,
   why the handler cannot clear it) and confirm or correct 20bc4ea51 against that exact path
   (uart_suspend_port shutdown -> deep -> s3c24xx_serial_resume_noirq -> uart_resume_port -> startup ->
   request_irq). If 20bc4ea51 does not close the r19 path, fix it.
2. Cherry-pick 20bc4ea51 onto uart-a (keep its author/trailer; if you change it, a separate commit with
   the Opus trailer explaining why). Its host test must run and pass in this tree.
3. Fold in the two deferred LOWs from Sol uart-a R4: pinctrl-samsung.c:1917 (resume_early returns before
   the bank/pin-mask line when the pclk fails: print it first) and sleep-1.md:1538 (RC0 diagnostics come
   in resume_noirq, before the resume_early warning: fix the order).
4. Add an r20 diagnostic (bounded, one line per deep cycle, no data payloads): at the BT UART's resume
   startup, before request_irq, log UINTP/UINTSP/UINTM/UCON/ULCON/UFSTAT/UMSTAT of 10840000.serial.
5. sleep-1.md section 21: r19 result, the UART mechanism, what r20 must show (no storm, BT works after deep,
   the new UART line, everything r19 showed fixed stays fixed).
Tests (UART, pad-restore, sleep, watch, eint), W=1 on changed objects, Image rebuilt. Report (under 20
lines): mechanism with evidence, commits, tests, Image sha256.
