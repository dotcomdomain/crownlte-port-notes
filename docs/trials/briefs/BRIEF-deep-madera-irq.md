# Brief: deep sleep woken at once by the madera codec IRQ (r20 finding) - diagnose and fix

Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone. Worktree /mnt/ssd/r13-sol, branch uart-a
(HEAD 26c8e3a8f = r20 kernel), out /mnt/ssd/r13-sol-out. Create branch `madera-a` from 26c8e3a8f and work
there. Docs: Documentation/crownlte/sleep-1.md (sections 17-21). 4.9 reference sources as used in
section 20/21 (K49 paths).

## r20 evidence (read-only; C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r20-run-20261126-144748\:
## run-sheet-evidence.txt, serial capture, first-return-pmsg.bin; device data: quote only kernel lines)
- Step 1 s2idle 15 s PASS (RTC wake). BT UART storm fixed (r20 UART lines; IRQ 80 quiet), RC0 link up,
  pads 17/17.
- Step 2 deep, try 1: `slept+1`, suspended 0 ms, wake irq 109 madera, `deep cycle: slept psci=0 cal=0
  WAKEUP_STAT=0x80000000/0x8 ... 0 ms`, RETRY woken-before-the-alarm. Try 2: suspended 0 ms, wake irq
  `0 none`, WAKEUP_STAT=0x80000001/0x8, but `Resume caused by IRQ 109, madera IRQ`. Both deep cycles
  resumed fully (thaw 8 of 8, watch summary failed 0). About 17 s after the first deep resume:
  `irq 109: nobody cared`, `Disabling IRQ #109` (idle stats: ~1626/s on cpu0). No third try; PID1's
  420 s deadline restarted the phone (no panic).
- In r19 (stalled earlier in the UART) there was no `nobody cared`; in r18 there was one (pads were then
  restored late). The pad lines in r20: `17 of 17 banks ..., 15 retries, 5 banks with output DAT not read
  back` then `after the pad retention release: 0 of 5 banks still not read back` (writes took only after
  the release) in both cycles.

## Task
1. Root cause with evidence: why is the madera IRQ line asserted at (or right after) deep entry and
   unhandled after resume, when s2idle is clean? Candidates to confirm or rule out: the codec's supplies
   (PMIC LDO/buck suspend states in 6.12 vs 4.9: does SYS_SLEEP cut a codec rail -> codec reset -> IRQ pin
   asserted with a default polarity/mask the driver does not expect); the codec reset GPIO (gpg1-0) or
   its IRQ GPIO/EINT config across retention (the 5 banks whose output DAT only took after the release:
   which banks, does gpg1 belong to them, what does the codec see between retention release and the
   rewrite); the madera driver's own system suspend/resume (does 6.12 madera expect to keep power, does it
   re-sync regmap/irq masks after a power loss); the EINT wake config (edge vs level, filter) for 109.
   Use the r20 timestamps and the code; say what r21 must log to settle anything left open.
2. Fix it in the daily code paths, mainline-shaped and as small as the cause allows (lesson from uart-a
   R5-R7: no extra defensive layers that add new risk). If the codec must keep its rails in SYS_SLEEP,
   fix the DT/regulator suspend state the way 4.9 did (state the 4.9 evidence); if it loses power by
   design, the driver must resync after deep. No PMIC register writes from new code beyond what the
   regulator framework does for DT-declared suspend states; any DT change to PMIC regulator suspend
   states must be listed explicitly in the report (lead checks it against the owner's PMIC rule).
3. Add one bounded r21 diagnostic line if needed (madera IRQ status/mask/polarity once per deep cycle at
   resume, no data payloads).
4. Tests where the code allows, W=1 on changed objects, Image (and sleepu DTB if the DT changes, via
   /mnt/ssd/int14-tools/romram-src/build-dtb.sh). sleep-1.md section 22: r20 result, diagnosis, fix, what
   r21 must show.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; rm -rf only literal paths you created; do not leave stray files in the worktree. No
phone access; never type `adb`. Commit with `git commit -F <file>` as `dotcomdomain
<317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank line and
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push. /mnt/ssd has ~20 GB free; keep the
ko dirs intact.

## Report (under 25 lines)
Root cause with deciding evidence (file:line, log lines), fix commits, any DT regulator change listed,
tests, W=1, Image/DTB sha256, what r21 must show, open items.
