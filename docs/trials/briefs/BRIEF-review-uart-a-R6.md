# Review brief: uart-a R6 (UART fix round 2, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder).
Review `git diff b9941d933 828f37b6e` in /mnt/ssd/r13-sol (branch uart-a; bd443a02d driver+tests,
828f37b6e sleep-1.md 21.2/21.6). Your R5 findings and the lead's direction: BRIEF-uart-a-uart-fix2.md.

## Focus
1. R5 items closed? clear_pending before request_irq (samsung_tty.c:1429, :1463) with -EIO; IRQ_NONE when
   an entry did no work (:1039, :1093); s3c24xx_serial_hw_ok() gate in every MMIO callback, poll hooks,
   console write, handler (:227); pm callback clock pairing (:1601); wake-enabled path: IRQ disabled in
   resume_noirq (:2712), locked retry (:2644), fail_live hangup (:2630); park_tx before deep (:2457).
2. NORMAL path first: can any of this break a healthy BT UART or the console (hw_ok false when it should
   be true, IRQ left disabled after a good wake-enabled resume, park_tx stalling suspend or losing
   data, IRQ_NONE ratio under real traffic, console output dropped)? Locking (port->lock vs console
   lock, IRQ context), clock refcounts across s2idle and deep.
3. Stopping rule as before: findings that could break BT or any UART in normal use, leave a storm
   path, crash or hang the phone, or lose data. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 25 lines.
