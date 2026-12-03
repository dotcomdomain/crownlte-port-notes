# Brief: deep sleep still woken at 0 ms; wake status already set BEFORE entry (r22 finding) - diagnose and fix

Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone. Worktree /mnt/ssd/r13-sol, branch wake31-a
(HEAD 3f048e8df = r22 kernel; Image ef040b09 built from c4b0d84e8), Image out /mnt/ssd/r13-sol-out, DTB
/mnt/ssd/wake31-a-out. Create branch `wakeclr-a` from 3f048e8df and work there. Docs: sleep-1.md
sections 17-23 (esp. 23.5/23.6). 4.9 reference sources as used in sections 20-23 (K49 paths), incl. the
CAL/pmucal sources and 4.9 exynos-pm.c.

## r22 evidence (read-only; C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r22-run-20261126-220045\:
## run-sheet-evidence.txt, serial capture, pstore\; device data: quote only kernel lines)
- Both deep tries: `UART deep suspend: UCON 0xf3c5 -> 0xf3c0 (RX/TX IRQ modes off), UINTM 0xf`, then
  `deep: before the entry: 0x614=0xffff00ff 0x618=0xffff00ff 0x644=0x0; WAKEUP_STAT=0x80000000/0x8
  EINT_PEND=0x0 0x20 0x0 0x0`, then `deep cycle: slept psci=0 cal=0 WAKEUP_STAT=0x80000000/0x8
  EINT_PEND=0x0 0x20 0x0 0x0 0x60c=0x37eb7e39 0 ms`, `Resume caused by IRQ 80`. After resume the USI is
  back at option=00000003, everything else healthy (pads, RC0, thaw 8/8, codec, watch failed 0).
- So the status (and EINT_PEND word 1 = 0x20, gpa1-5) is already set before the firmware call, even on the
  FIRST deep try of the boot. Is the 0x8 a stale latch (from boot/bootloader/an earlier event) or a live
  level source still asserted after the USI stop? The pre-entry read cannot tell.

## Task
1. Root cause with evidence: how 4.9 (exynos-pm.c, CAL pmucal sequences, EL3/PSCI side as far as the
   sources show) clears WAKEUP_STAT / WAKEUP_STAT2 / the wakeup EINT pending registers around a
   SYS_SLEEP entry or after a wake (register, method: w1c vs write 0, where in the sequence). Check
   Opus's earlier claim "neither kernel clears WAKEUP_STAT before entry" against the CAL sequences
   (pmucal_system_enter/exit, the sys power-down sequences may clear status). Does the PMU even use
   WAKEUP_STAT as the abort source, or does a pending EINT / live wakeup line abort entry? Is gpa1-5
   (SD card detect, masked) pending relevant (EINT wakeup mask 0x60c and per-bank masks)?
2. Fix, mainline-shaped and small: clear the wake status / pending registers at the point and in the
   way 4.9/CAL does (cite it), only inside the existing sleep driver's deep-entry path. No new wake
   masks unless 4.9 masks the same thing (cite). No PMIC, charger, firmware or NVM writes.
3. r23 diagnostic (bounded, once per deep entry): after the clear, read back WAKEUP_STAT/STAT2/EINT_PEND
   right before the call, so r23 shows whether the bit re-sets at once (live source) or stays clear
   (stale latch). If live: say which signal it can be (BT UART USI clock request after the stop? another
   STAT2 bit-3/4 source?) and what r23 must log to name it.
4. Tests where the code allows, W=1 on changed objects, Image (DTB only if needed). sleep-1.md section
   24: r22 result, diagnosis, fix, what r23 must show, open items (carry 23.6).

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; rm -rf only literal paths you created; no stray files in the worktree. No phone
access; never type `adb`. Commit with `git commit -F <file>` as `dotcomdomain
<317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank line and
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push. Keep the ko dirs intact.

## Report (under 25 lines)
Root cause with deciding evidence (file:line, log lines), 4.9 clear method and place, fix commits, tests,
W=1, Image/DTB sha256, what r23 must show, open items.
