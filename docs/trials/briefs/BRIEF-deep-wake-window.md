# Brief: deep wake status set INSIDE the entry window (r23 finding) - localise, test, then fix

Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone. Worktree /mnt/ssd/r13-sol, branch wakeclr-a
(HEAD 1c6c5ccf5 = r23 kernel; Image 29f0bdde from cd49f611b), Image out /mnt/ssd/r13-sol-out, DTB
/mnt/ssd/wake31-a-out. Create branch `wakewin-a` from 1c6c5ccf5 and work there. Docs: sleep-1.md 17-24.
4.9 reference sources as used in 20-24 (K49 paths, CAL flexpmu tables, 4.9 BT/UART drivers and DT).

## r23 evidence (read-only; C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r23-run-20261126-230939\;
## device data: quote only kernel lines)
- Deep try 1: `.prepare_late` clear reads 0x0/0x0 (write 0 -> 0x0/0x0), USI stop read back 0x4, UART
  UCON 0xf3c5 -> 0xf3c0 UINTM 0xf; yet the read-only pre-entry line right before the call shows
  `WAKEUP_STAT=0x80000000/0x8 (new bits)` and EINT_PEND 0x0 0x20 0x0 0x0; firmware returns at once
  (0 ms), resume decode STAT2 bit 3 -> IRQ 80 (BT UART, SPI 422). Try 2: write 0 clears STAT bit 0 and
  STAT2 bit 3 (not W1C); bit 31 survives both writes; STAT2 bit 3 back by the call.
- So something between .prepare_late and the PSCI call raises STAT2 bit 3 (and bit 31): CPU offlining,
  IRQ disable, syscore_suspend, the sleep driver's own steps in e9s_enter (mask writes, CAL arming,
  pad/retention or PMU sequences), or a live BT UART input (RX/CTS activity from the BT chip; its
  BT_WAKE/device-wake and HOST_WAKE handling differs from 4.9: HOST_WAKE gpa2-3 unarmed in 6.12).

## Task
1. Source analysis: list every step in that window in order (6.12 suspend.c + this driver + CAL arming),
   and for each say whether it could raise STAT2 bit 3 / STAT bit 31. What are SPI 422's two STAT2 inputs
   (bits 3 and 4) per K49 - UART interrupt vs RX-activity/clock-request wake detect? What does 4.9 do
   with the BT chip at suspend (BT_WAKE/device-wake GPIO level, RTS/flow control, the BT stack's sleep
   handshake, bcm/brcm lpm driver) that 6.12 does not, and what state are the BT UART pins and BT GPIOs
   in at deep entry on 6.12 vs 4.9 (CON/DAT/PUD and PDN)?
2. r24 instrumentation (bounded, read-only, deep entries only, no data payloads): read WAKEUP_STAT/STAT2
   at several points across the window that this driver controls or can hook without new risk (e.g. end
   of .prepare_late, syscore suspend, start of e9s_enter, after each mask write, after CAL arm, right
   before the call) and print them as ONE compact line per deep entry after resume (stored in the
   existing note/log mechanism, not printed with IRQs off). Plus at entry: the BT UART's UINTP/UINTSP/
   UFSTAT/UMSTAT/UTRSTAT and the levels of the BT UART RX/CTS pads and the BT GPIOs (device-wake,
   host-wake, reg-on).
3. Trial-only A/B in the same r24 (gated so it can only run under the sleepu trial plan, off in daily
   builds, logged loudly): on the plan's deep RETRY (try 2 only), additionally mask the SPI 422 STAT2
   wake inputs through the existing wake-mask write path (0x644 or the register 4.9 uses; cite) so r24
   shows whether deep then sleeps to the RTC alarm. Restore the mask on resume. Say exactly what is
   masked and why that is safe for a 15 s trial (BT wake is not needed in the trial).
4. If the source analysis already identifies a clear 4.9-matching daily fix (e.g. a missing BT
   device-wake deassert / pad PDN state for the BT UART pins as with the codec in r21), implement it as a
   SEPARATE commit and say so; r24 try 1 then tests it and try 2 the mask A/B. Mainline-shaped, small, no
   extra defensive layers. No PMIC, charger, firmware or NVM writes.
5. Tests where the code allows, W=1 on changed objects, Image (DTB via build-dtb.sh if the DT changes;
   list DT changes). sleep-1.md section 25: r23 result, analysis, what each r24 outcome means.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; rm -rf only literal paths you created; no stray files in the worktree. No phone
access; never type `adb`. Commit with `git commit -F <file>` as `dotcomdomain
<317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank line and
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push. Keep the ko dirs intact.

## Report (under 25 lines)
Window steps and the prime suspect with evidence (file:line), SPI 422 inputs, 4.9 vs 6.12 BT/UART pin
and GPIO state, commits (fix vs trial-only), DT changes, tests, W=1, Image/DTB sha256, r24 outcome table.
