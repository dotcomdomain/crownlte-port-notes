# Brief: deep sleep woken at once by WAKEUP_STAT bit 31 (r21 finding) - diagnose and fix

Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone. Worktree /mnt/ssd/r13-sol, branch madera-a
(HEAD f2e75fd6a = r21 kernel), out /mnt/ssd/r13-sol-out. Create branch `wake31-a` from f2e75fd6a and work
there. Docs: Documentation/crownlte/sleep-1.md (sections 17-22, esp. 22.6 open items). 4.9 reference
sources as used in sections 20-22 (K49 paths).

## r21 evidence (read-only; C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r21-run-20261126-203209\:
## run-sheet-evidence.txt, serial capture, pstore\, post-run-checks.txt; device data: quote only kernel lines)
- Step 1 s2idle 15 s PASS (RTC, irq 84 s2mps18-irq). Codec fixed: after each deep cycle `codec IRQ after
  the deep sleep: IRQ1_STATUS_1 0x0 ... BOOT_DONE clear ... irq 109 enabled`; no nobody cared.
- Step 2 deep, tries 1 and 2: `slept+1`, suspended 0 ms, wake irq `0 none`,
  `WAKEUP_STAT=0x80000000/0x8`, EINT_PEND `0x0 0x20 0x0 0x0`, `WAKEUP_STAT bit 31 (SPI -1, no Linux IRQ)`,
  RETRY woken-before-the-alarm. CPU_SUSPEND INFORM=0x4, full thaw, watch failed 0. r20 try 1 also had
  0x80000000 (with the codec EINT pending as well); r20 try 2 had 0x80000001.
- Open questions: what source bit 31 is on 9810 (4.9 wakeup-source tables, PMU WAKEUP_MASK/WAKEUP_MASK2/
  WAKEUP_MASK3 and EINT wakeup mask setup, CAL pmucal sys/wakeup sequences); whether the second word
  (0x8) and the EINT_PEND word 2 value 0x20 relate (which GPIO bank/pin is bit 5 of that word, and is it
  wake-enabled in 6.12 but masked in 4.9); whether 6.12 leaves a wakeup mask bit open that 4.9 masks, or
  fails to clear a latched WAKEUP_STAT/EINT pending before entry; whether a wake source stays asserted
  (level) through entry.

## Task
1. Root cause with evidence: map bit 31 (4.9 headers/CAL/DT, the 6.12 sleep driver's wakeup mask and
   EINT wakeup mask writes, the order of clearing WAKEUP_STAT/EINT pend vs. arming). Compare the exact
   mask values 6.12 writes at deep entry with what 4.9 writes for the same config (state both). Use r20
   and r21 lines; say what r22 must log to settle anything left open.
2. Fix it in the daily code paths, mainline-shaped and as small as the cause allows (lesson from uart-a
   R5-R7: no extra defensive layers). Genuine wake sources (RTC alarm, power key, PMIC, USB/charger,
   modem/BT/Wi-Fi host-wake that the daily driver needs) must still wake the phone; if you mask something,
   say why it is not a needed wake source, citing 4.9. No PMIC, charger, firmware or NVM writes. PMU
   register writes only where the existing sleep driver already writes wake masks/pending.
3. One bounded r22 diagnostic line if needed (per deep entry: the wake masks written and pending state
   just before entry; per resume: decoded source of every WAKEUP_STAT bit set; no data payloads).
4. Tests where the code allows, W=1 on changed objects, Image (and sleepu DTB if the DT changes, via
   /mnt/ssd/int14-tools/romram-src/build-dtb.sh). sleep-1.md section 23: r21 result, diagnosis, fix,
   what r22 must show, open items (carry 22.6 forward, incl. UINTSP 0x4 after the clear and the pad
   line still reporting 5 banks).

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; rm -rf only literal paths you created; do not leave stray files in the worktree. No
phone access; never type `adb`. Commit with `git commit -F <file>` as `dotcomdomain
<317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank line and
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push. Keep the ko dirs intact.

## Report (under 25 lines)
Root cause with deciding evidence (file:line, log lines), 4.9 vs 6.12 mask values, fix commits, what
still wakes the phone, tests, W=1, Image/DTB sha256, what r22 must show, open items.
