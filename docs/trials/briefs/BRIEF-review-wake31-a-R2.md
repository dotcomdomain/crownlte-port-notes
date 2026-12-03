# Review brief: wake31-a R2 (deep sleep woken at 0 ms; USI clock request at entry)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wake31-a.
Round 2: review `git diff c73047270 wake31-a` (014bbcf2b USI wrapper, 2247d7ed9 UART, 814f1c877 sleep
driver, 4784a38e4 sleep-1.md) against your R1 findings (R1 brief:
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-review-wake31-a-R1.md; fix brief: ...\BRIEF-wake31-a-fix2.md),
then the whole `git diff f2e75fd6a wake31-a` once more for anything round 2 broke. Evidence and 4.9
references as in the R1 brief. DTB unchanged since R1 (/mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb).
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. Each R1 item closed? (9810-only scope; stop only when pm_suspend_target_state == PM_SUSPEND_MEM and
   that value is right at noirq time, incl. the sleep driver's deep-refused -> s2idle arbiter; UART deep
   suspend masks UINTM and clears UCON RX/TX modes before the wrapper stop, in K49's order; UCON
   restored before IRQ delivery on normal and aborted resume; bad diagnostic table never fails probe.)
2. New risk from round 2: the UART suspend change on ports that are not wake-enabled or not open; BT
   (HCI over ttySAC1) after a deep cycle; a console port; the three updated UART test expectations
   (changed to fit the code, or because the behaviour should change?).
3. Stopping rule as R1: only findings that could break BT/UART or the console in normal use, keep deep
   sleep from completing, break a healthy s2idle or deep cycle, lose a needed wake source, or hang/crash
   the phone block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
