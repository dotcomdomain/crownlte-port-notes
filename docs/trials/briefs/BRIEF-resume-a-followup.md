# Brief: follow-up on the chosen resume-hang change (branch resume-a) before r18

Two independent answers to the r17 resume hang were judged blind; resume-a (worktree /mnt/ssd/r13-sol,
out dir /mnt/ssd/r13-sol-out, commits 6f3e5f02e..92bed1eaf on f3eb3d09c) won with both judges (its
GIC-loop diagnosis matches the r17 vmlinux). The other, resume-b (4aee75cdd, readable with
`git show` in the same repo), has a useful second reset route. Add new commit(s) on resume-a.
Original task: C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-resume-hang.md.

## Do (all required before an unattended phone run)
1. CL0 watchdog as a reset route must be proven, not assumed:
   a. Serialize the s2idle suspend-side PMU WDT reset mask/stop (s3c2410_wdt.c ~:1447-1476,
      ~:1842-1854) against the sleep-watch re-arm (`stop_petting_rearm`), so suspend cannot mask or
      stop the reset after the re-arm.
   b. When re-arming or deciding to rely on CL0, verify PMU reset routing (0x408 / 0x40c bit(s)) AND
      that WTCNT is counting down (two reads), not just WTCON; log PMU 0x408/0x40c and WTCON/WTCNT
      in the stage-2 report.
   c. A deep cycle where the watchdog was lost must have a re-arm path too.
2. Second reset route: port resume-b's checked panic-SWRESET exception in the restart guard
   (exynos9810-diagnostic-restart.c, resume-b ~:600-635: SWRESET on the panic CPU with CAL,
   revision, INFORM and DFD re-checked, normal INFORM so sboot boots Lineage), gated narrowly on a
   panic raised by the sleep-watch driver (not every panic), so a CL0 that fails after SYS_SLEEP does
   not leave the phone dark. Order: report -> stop petting -> panic -> (panic=30) checked SWRESET ->
   CL0 as backstop. Explain why this does not conflict with the separate panic-restart design (branch
   panic-a-opus, design C:\Users\Patrick\tools\panic-restart-design-r8.md) and keep it trial-gated.
3. Fix the unlocked irqaction->name read in the stall report (exynos9810-sleep-watch.c ~:147-161;
   kernel/irq/manage.c teardown): take the right lock / RCU, copy the name, or omit it when it cannot
   be read safely; must stay safe from hard-IRQ context.
4. Cover the s2idle-stall path (softlockup_panic -> refused restart -> s2idle-stopped CL0): either the
   sleep-watch window covers it or the re-arm happens; say which.
5. Doc fix: a SWRESET with normal INFORM also returns the shim to Lineage (not only a watchdog reset).
6. Tests for each; build Image + trial DTB in /mnt/ssd/r13-sol-out; W=1 clean; save the Image, vmlinux,
   System.map and DTB together (copy them into a new dir /mnt/ssd/int16-tools/ko-sleepu-r18-pre, so a
   later build cannot overwrite the symbols).

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`; `make -j2`; /mnt/ssd ~0.9 GB free, the
new ko dir must stay < 100 MB. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no
recursive greps over /mnt/ssd; never `git worktree remove`; rm -rf only literal paths you created. No
phone; never type `adb`. Commit with `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
message ending with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Do not push.

## Report (under 25 lines)
Commits, per-item fix with file:line, the final timeline (stall -> report -> panic -> SWRESET/CL0 ->
Lineage), tests, Image/DTB sha256, ko dir.
