# Review brief: wake31-a R1 (deep sleep woken at 0 ms; USI clock request at entry)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wake31-a.
Review `git diff f2e75fd6a wake31-a`: 5b40ceb67 (exynos-usi suspend_noirq clears CLKREQ_ON and sets
CLKSTOP_ON for UART-mode clkreq-on blocks; resume_noirq restores), b5b3d7b45 (sleep driver decodes
WAKEUP_STAT2 via a new DT property samsung,wakeup-stat2-irqno = <100 98 35 422 422 108>, plus one
pre-entry line per logged deep entry), c73047270 (sleep-1.md section 23 with the diagnosis). Task brief:
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-wakeup-bit31.md. r21 evidence (read-only, device
data: quote kernel lines only): C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r21-run-20261126-203209\
(r20: ...\int16-sleepu-r20-run-20261126-144748\). New DTB /mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb;
r21's is /mnt/ssd/int16-tools/ko-sleepu-r21. 4.9 reference sources as cited in sleep-1.md 20-23.
Rules: read-only; no kernel builds; dtc/fdtdump into a fresh /tmp dir you remove afterwards is fine; no
device access of any kind. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive
greps over /mnt/ssd (inside the worktree is fine); never `git worktree remove`; do not create files in
the worktree.

## Focus
1. Diagnosis: WAKEUP_STAT2 (0x640) bit 3 = SPI 422 = uart@10840000 per 4.9's wakeup_stat4 table; the
   wrapper left at CLKREQ_ON (USI option 0x3) asserts it at entry; 4.9 stopped the USI in every suspend.
   Agree? Check the 4.9 references and r12/r20/r21 lines. Is anything else a better fit?
2. The fix: which USI blocks it touches (BT UART only? the debug/console UART? I2C USIs excluded?), the
   order against the UART driver's own suspend/resume (uart-a's context restore before IRQ delivery,
   clear-pending before request_irq), s2idle behaviour (4.9 did it in every suspend; does a
   no_console_suspend console or the BT wake path lose anything), the restore on resume including after
   an aborted suspend, and the register access itself (clock on, locking, bits).
3. Diagnostic: read-only, bounded, safe context; the new DT property's binding and parsing (bad/missing
   property handled; table length vs register bits).
4. Stopping rule: report findings that could break BT/UART or the console in normal use, keep deep sleep
   from completing, break a healthy s2idle or deep cycle, lose a needed wake source, or hang/crash the
   phone. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
