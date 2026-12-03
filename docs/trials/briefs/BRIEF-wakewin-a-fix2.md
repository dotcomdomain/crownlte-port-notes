# Brief: wakewin-a fix round 2 (Sol R1: CHANGES)

Same worktree, out dirs and rules as BRIEF-deep-wake-window.md: /mnt/ssd/r13-sol, branch wakewin-a
(HEAD cfacf5b64), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never
type `adb`; no stray files in the worktree. Keep it small; no new defensive layers.

## Findings and the lead's decision
1. HIGH NORMAL samsung-bcm43xx-bt.c:935 / serial_core.c:2413: BT_WAKE falls at .suspend, possibly before
   ttySAC1's uart_suspend_port() drains TX (controller may withdraw CTS -> drain timeout -> truncated HCI
   packet); UART resume can restart queued TX before BT_WAKE rises. No device link orders them (crownlte
   uses a userspace tty).
   DECISION: lower BT_WAKE in the bcm43xx driver's .suspend_noirq (all devices' .suspend, incl. the UART
   drain, have run) and raise it in .resume_noirq (before any device's .resume restarts TX). Check the
   GPIO set is safe in noirq context (non-sleeping gpiod / MMIO pinctrl; cite) and that the UART's own
   noirq steps (deep save/stop from uart-a/wake31-a) are not disturbed by the order between the two noirq
   callbacks (state the order or why it does not matter).
2. HIGH NORMAL samsung-bcm43xx-bt.c:942 / serial_core.c:2387: in s2idle a wake-enabled ttySAC1 RX wake
   is lost once BT_WAKE falls (host wake is unarmed on 6.12; 4.9 paired BT_WAKE low with wakelocks and
   a wake-armed host wake IRQ).
   DECISION: lower BT_WAKE ONLY for a deep (SYS_SLEEP) suspend (pm_suspend_target_state ==
   PM_SUSPEND_MEM, decided at suspend time as elsewhere in this series). s2idle behaves exactly as
   before. In deep the UART cannot wake across SYS_SLEEP anyway (it is reset). Document in sleep-1.md 25:
   arming host wake (gpa2-3) as a deep wake source, as 4.9 did, is the next BT item and is kept out of
   r24 on purpose to isolate the BT_WAKE result.
3. LOW FAULT exynos9810-sleep.c:1285/:1300 (trial-only mask): if try 1 ends before CAL writes the masks
   and the boot 0x644 differs from the DT value, try 2 overwrites it and a pre-CAL abort restores the DT
   value. Restore the SAVED value on every path; check the write and the read-back results (log once on
   mismatch).
4. LOW NORMAL samsung_tty.c:2684 / exynos9810-sleep.c:1190/:1441: UMSTAT reads may consume the CTS delta
   latch. Drop the UMSTAT read from the new instrumentation (UINTP already shows a modem interrupt). Keep
   the other window reads; note in 25 that the reads shift the sampling slightly.
5. LOW NORMAL sleep-1.md:3751: a 15 s RTC wake with the 80 s watchdog gives `INCONCLUSIVE:
   watchdog-not-tested`; say in 25.8 that duration + wake irq answer r24's question.
Tests: BT sleep test updated (deep lowers in noirq and raises in resume_noirq; s2idle untouched; abort
balanced; powered-off no-op), trial-mask restore cases, sleep suite, UART suites, mutants; W=1 on changed
objects; Image rebuilt (DTB only if needed; say). Report (under 12 lines): commits, file:line per item,
tests, Image sha256.
