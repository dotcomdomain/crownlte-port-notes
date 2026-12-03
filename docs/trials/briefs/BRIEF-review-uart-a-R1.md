# Review brief: uart-a R1 (deep-resume GPIO pad restore + trial watch in-flight line)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.

## Where
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch uart-a.
Review `git diff 214d6419d uart-a` (3 commits: 832a4018e fix, f04e4ecf1 trial watch, b0d2996be
sleep-1.md section 20 with the diagnosis). The task brief the coder had:
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-uart-storm.md. 4.9 reference sources are
referenced in section 20 (K49 paths). r18 evidence (read-only; holds device data, quote only the kernel
lines you need, never identifiers): C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r18-run-20261126-092728\pstore\.

## Focus
1. Is the diagnosis right? Claim: deep SYS_SLEEP resets the GPIO registers of FSYS0/FSYS1/PERIC0/PERIC1
   while pads are held by retention; cal_pm_exit releases retention in syscore resume; 6.12 restored the
   registers only at resume_early, so during resume_noirq the pins ran on reset values (PCIe RC0
   WL_REG_ON/PERST#, madera reset, BT expander RESET#). Check the CAL code, the 4.9 order, and the r18
   timestamps. Is the BT UART storm link plausible, and is anything else needed for it (a second
   independent arm proposed restoring and verifying the UART's own registers in noirq before IRQ
   delivery: needed in addition, or not)?
2. Correctness of the fix: save point in .enter vs later register changes; restore before
   cal_pm_exit AND cal_pm_earlywakeup; every bank covered, no other block's registers written; the
   later resume_early restore not undoing anything; s2idle unaffected; refusal/fault paths
   (E9810_REF_PADS, E9810_FAULT_PADS) leave the phone in a safe state; locking and context (syscore,
   IRQs off, no sleeping calls).
3. Trial watch f04e4ecf1: the in-flight line always printed, PM task stack: safe in the panic notifier
   (no sleeping, bounded output, locks)?
4. Tests: do they prove the order (restore before the CAL exit) and the failure paths?
Rules: read-only; you may run the host tests under tools/testing/crownlte into a fresh /tmp dir you
remove afterwards; no kernel builds; no phone access; never type `adb`. NEVER touch
/mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree
is fine); never `git worktree remove`.

## Report
APPROVE or CHANGES; findings with severity (HIGH/MED/LOW), NORMAL (daily path) or FAULT (only after
another failure), file:line, one-line scenario, confirmed or reasoned. Under 30 lines.
