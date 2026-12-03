# Brief: deepret-a fix round 2 (Sol R1: CHANGES, plus the resume-order suspect)

Same worktree, out dirs and rules as BRIEF-deep-noreturn.md: /mnt/ssd/r13-sol, branch deepret-a (HEAD
c829f95eb), Image out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type
`adb`; no stray files in the worktree. No PMIC/charger/firmware/NVM writes. Keep it small and
4.9-shaped.

## Lead decision: resume order as 4.9
Sol's strongest resume-order suspect: 6.12 runs the MCT broadcast tick_resume (exynos9810-mct-bc.c:304,
:365) - and other syscore resumes - BEFORE the CAL exit restores the Q-channels/bus muxes they need
(flexpmu_cal_system_exynos9810.h:210,293); 4.9 runs the CAL exit EARLY in syscore resume (K49
exynos-pm.c:626/640) and restores CL0 after it (K49 s3c2410_wdt.c:1051-1085). Make 6.12 do the same:
the CAL exit (with whatever must precede it - the pad restore before the retention release, per section
20) runs first on the deep resume path, before the GIC/timekeeping/MCT/pinctrl syscore resumes (choose
the mainline-shaped way: syscore registration order, or directly after cpu_suspend() returns in .enter
if the pad restore can move with it; state which and why, citing the 6.12 syscore_resume order). Then
the CL0 re-arm, then everything else. Verify nothing that runs before the CAL exit touches a block whose
clock/Q-channel the CAL exit restores. sleep-1.md 26: the old and new order side by side with 4.9.

## Sol R1 findings
1. HIGH s3c2410_wdt.c:1723: CL0 read before CAL restores its PERIS mux/Q-channel -> closed by the order
   above (re-arm after CAL exit, as K49).
2. HIGH exynos9810-sleep.c:1832: the `back` crumb's four PMU reads run before the trial gate, also on
   daily boots; a stall leaves `smc` last though cpu_suspend() returned. First write a RAM-only `ret`
   marker (no MMIO), then do the PMU reads only under the trial gate.
3. HIGH FAULT exynos9810-sleep.c:1441,2295: a panic before the CAL exit or a CAL-exit error can reach AP
   RTC MMIO before its APB clock is back. Track a known-safe clock state (set after a successful CAL exit
   / before entry) and only touch the AP RTC when it is safe; otherwise skip and note it (a warm boot then
   leaves the alarm armed: say what clears it - 4.9 masks bit 1, the next trial's arming rewrites it).
4. MED s3c2410_wdt.c:1731: deep_return=0 checks WTCON/WTDAT only. Also confirm WTCNT is counting
   (two reads) and the reset routing/mask register the existing CL0 backstop relies on is set; or name
   the crumb for what it proves.
5. MED sleep-1.md:4117,4137: the r25 reading table overstates. `smc` precedes cpu_suspend(); `ret`/`back`
   alone leaves the CL0 helper in scope; bit 0 alone means EINT, not specifically the PMIC RTC - correlate
   the earliest wake snapshot, entry status, elapsed time and IRQ 84. Rewrite the table accordingly,
   with the new order's crumbs.
Tests: sleep suite incl. crumb and AP RTC scenarios (order, gate, safe-clock), wdt model, plan, watch,
pad-restore, EINT, BT, UART suites; mutants for the moved CAL exit and the gate; W=1 on changed objects;
Image rebuilt. Report (under 15 lines): commits, the chosen order with 6.12 and K49 citations,
file:line per item, tests, Image sha256.
