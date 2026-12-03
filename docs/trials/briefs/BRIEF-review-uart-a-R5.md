# Review brief: uart-a R5 (BT UART resume fix integrated after r19)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder).
Review `git diff f8a1142e3 b9941d933` in /mnt/ssd/r13-sol (branch uart-a): b5d559a5e = cherry-pick of
uart-b 20bc4ea51 (UART context restored before IRQ delivery), 36828c28b = follow-up (restore failure
fails the port with -EIO instead of returning before uart_resume_port; wake-enabled port's stale
ERROR/MODEM latches cleared after deep; handler acks ERROR/MODEM but returns IRQ_NONE; r20 register line
before request_irq), def1bf9f7 (R4 LOW pinctrl), b9941d933 (sleep-1.md section 21 + 20.4 order).
Task brief: BRIEF-uart-a-r19-uart.md. r19 evidence: int16-sleepu-r19-run-20261126-121849\ (pstore,
run-sheet-evidence.txt; device data: quote kernel lines only).

## Focus
1. Mechanism in sleep-1.md 21: UINTP latch set while UINTM was 0 after the deep reset, handler only acks
   RXD/TXD, stuck bit ERROR or MODEM (unproven; r20 line). Agree? Anything that still lets the r19 path
   (shutdown at suspend -> deep -> resume_noirq -> uart_resume_port -> startup -> request_irq) storm?
2. NORMAL path: a healthy BT UART across s2idle and deep (open tty, wake-enabled or not), console/other
   UARTs untouched, no data loss on a live port, IRQ_NONE never returned for real RX/TX work (no
   false genirq disable of a working BT UART). Locking (port->lock, IRQs) and clock order.
3. FAULT path: failed restore -> port failed with -EIO: BT stack behaviour, no crash, no storm.
4. Stopping rule: findings that could break BT or any UART in normal use, leave a storm path, crash or
   hang the phone, or lose data. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 25 lines.
