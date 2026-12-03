# Review brief: deepret-a R1 (first real deep sleep never returned: crumbs, early watchdog re-arm, trial AP RTC backup wake)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch deepret-a.
Review `git diff 7096257a1 deepret-a`: a61a14e06 (pstore console crumb helper, no printk), c9461106f
(s3c2410 wdt: s3c2410wdt_crownlte_deep_return() re-arms CL0 right after the SMC returns), d2a070d41
(sleep driver: crumbs enter/smc/back/wdt/sys/pads/cal/done + the re-arm), c378be8e6 (sleep-1.md 26),
2c11d53da (TRIAL-ONLY AP RTC rtc@141E0000 backup wake at +20 s via WAKEUP_MASK 0x610 bit 1, saved and
restored; taken back in syscore resume after the CAL exit), c829f95eb (sleep-1.md 26.7/26.8). Task
briefs: C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-deep-noreturn.md and BRIEF-deepret-a-rtc2.md
(same dir). r24 evidence (read-only; device data: quote kernel lines only):
C:/Users/Patrick/tools/trial-romram-20261104/int16-sleepu-r24-run-20261127-002516/ (pstore/, hang-state.txt).
Earlier reviews: BRIEF-review-wakewin-a-R1.md/R2.md (same dir). 4.9 references as cited in sleep-1.md 26.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. Diagnosis: r24's first non-aborted deep entry never returned; ranking (b) SYS_SLEEP entered, wake
   never completed > (c) resume died before printk > (a) stall pre-SMC; entry handshake identical to 4.9
   field by field (sleep-1.md 26.3). Agree? Anything in the 6.12 entry/resume (syscore order: CAL exit
   last vs 4.9 early; GIC/timer/MCT restore before CAL exit; quarantined ACPM channels; modem never
   booted) that you would rank higher, with evidence?
2. Crumbs: safe in every context they run (IRQs off, before/after the SMC with caches/MMU as they are,
   CPU0 only), bounded, no printk, cannot corrupt the pstore record that the owner's next boot reads.
3. Watchdog re-arm right after the return: correct register sequence vs K49 s3c2410_wdt.c:1051-1085,
   no false reset on a healthy resume or s2idle, interaction with the existing CL0 backstop/panic route,
   daily-code impact.
4. Trial AP RTC: gate (daily DT cannot enable), register access only when its clock domain is up
   (arming in .prepare_late, take-back after CAL exit), restore of 0x610 and disarm on every path, no
   conflict with the PMIC RTC; the panic disarm.
5. Stopping rule: only findings that could hurt daily use, let trial-only code act in daily use, make
   r25's crumbs misleading, cause a reset/hang on a healthy cycle, or lose a needed wake block
   approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
