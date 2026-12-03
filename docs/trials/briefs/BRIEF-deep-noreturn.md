# Brief: first real deep sleep never returned (r24) - diagnose the wake/resume path and a sleep-proof return

Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone. Worktree /mnt/ssd/r13-sol, branch wakewin-a
(HEAD 7096257a1 = r24 kernel; Image d7b4f077 from 2816d8ff3/6c5a69dd2), Image out /mnt/ssd/r13-sol-out,
DTB /mnt/ssd/wake31-a-out. Analysis first; create branch `deepret-a` from 7096257a1 only for code you
propose. Docs: sleep-1.md 17-25. 4.9 reference sources (K49 paths: exynos-powermode.c, exynos-pm.c,
cal-if pmucal/flexpmu, psci, the 4.9 DT wakeup and PMIC/RTC nodes, sec_debug).

## r24 evidence (read-only; C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r24-run-20261127-002516\:
## pstore\ (pmsg), run-sheet-evidence.txt, hang-state.txt; device data: quote only kernel lines)
- s2idle 15 s PASS (irq 84). Deep try 1: BT_WAKE 1 -> 0, UART UCON cleared, USI 0x4, wake status
  0x0/0x0 at the .prepare_late clear, RTC alarm set (+15 s), `PMIC IRQ wake armed (irq 84, gpa0-1)`,
  wdt `kept armed, timeout 80 s`, non-boot CPUs down, `EINT wake: PMU 0x60c 0x0 -> 0x37eb7e39` at
  202.879 s - then nothing. No resume, no wdt reset, no RTC wake, no sleep-watch/CL0/PID1 return; dark
  ~19 min until the owner's key action (tap Power, then if needed Power+VolDown - unknown which worked).
  Reset reason RPON, rst_stat 0x20000000. No new pstore dmesg record.
- Every earlier deep try (r12-r23) returned from the firmware at once (psci=0, 0 ms): the real
  power-down -> wake -> cold CPU0 resume path has NEVER been exercised on 6.12.

## Task
1. Where can it have stopped? Rank with evidence: (a) stall in the steps after 202.879 s and before
   the PSCI call (syscore remainder, .enter, CAL arm - compare with r23 where these ran and returned);
   (b) SYS_SLEEP entered and no wake reaches the PMU (is gpa0-1 / irq 84's EINT really an enabled wake
   input in 0x60c/0x610 as 4.9 arms it? is the S2MPS18 RTC alarm routed to that pin in SYS_SLEEP; any
   4.9 step for the PMIC/RTC wake that 6.12 lacks?); (c) woken but the resume path dies before printk
   (PSCI power_state and entry point vs 4.9, cpu_resume address, any PMU INFORM/resume-address register
   4.9 or the firmware expects, EL3 context, MMU/caches, CAL exit, GIC/timer restore before printk).
   Compare the 6.12 entry handshake with 4.9 field by field and cite both.
2. A sleep-proof return for trials: what can end a dead SYS_SLEEP without owner hands and without PMIC,
   charger, firmware or NVM writes outside named gates? Consider: whether the APM/PMU has a sleep timeout
   or wakeup timer usable from the existing sleep driver; whether the CPU watchdog keeps counting in
   SYS_SLEEP on 9810 (4.9 behaviour, clock/power domain); anything 4.9 used. If the only option needs a
   PMIC write (e.g. a PMIC watchdog / manual reset), describe it precisely (register, value, revert) so
   the lead can ask the owner for a named gate - do not implement it.
3. Breadcrumbs for an attended r25: a bounded way to see how far the resume got after a forced restart
   (e.g. step codes written to a register or RAM area that survives the owner's restart and SYS_SLEEP -
   pstore RAM, a PMU INFORM scratch register 4.9/sec_debug leaves free; cite that it is free and
   survives). Read-only on the next normal boot.
4. Implement only what is safe and small (breadcrumbs, any clear entry/resume fix with 4.9 evidence) on
   deepret-a; tests, W=1, Image. sleep-1.md section 26: r24 result, ranking, return-path options, what an
   ATTENDED r25 must show.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; rm -rf only literal paths you created; no stray files in the worktree. No phone
access; never type `adb`. No PMIC/charger/firmware/NVM writes in code. Commit with `git commit -F
<file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank
line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push. Keep the ko dirs intact.

## Report (under 30 lines)
Ranked causes with deciding evidence (file:line, both trees), the 4.9 vs 6.12 handshake differences,
return-path options (incl. any that need an owner gate, described precisely), breadcrumb design,
commits, tests, Image sha256, what attended r25 must show.
