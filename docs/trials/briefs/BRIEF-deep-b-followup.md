# Brief: follow-up on the chosen deep-refusal fix (branch deep-b) before the next phone run

Two independent fixes for the r16 deep-refusal hang were judged blind; deep-b (3a965a160, worktree
/mnt/ssd/pa-sol, out dir /mnt/ssd/pa-sol-out) was chosen by both judges as safer for the daily
kernel. The other one, deep-a (355e15fec + 7dd1834d0, in /mnt/ssd/r13-sol), had better diagnostics
and docs. Add ONE new commit on top of deep-b in /mnt/ssd/pa-sol (stay on branch deep-b; do not
touch /mnt/ssd/r13-sol except reading deep-a with `git show`). Task brief of the original task:
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-refusal-hang.md.

## Do
1. Diagnostics, ported from deep-a's ideas (adapt, do not copy blindly):
   - The refusal/cancel line must print GRP2 pending and EVENT_INT_EN_GRP2 (and INFORM) as read
     BEFORE e9s_cal_cancel() clears them, plus the reason.
   - Per-CPU thaw progress printed only from online CPUs: before each CPU_ON from CPU0
     ("thaw: cpuN CPU_ON next ..."), after the CPU is online ("thaw: cpuN online ..."), and a final
     "thaw: done, N of 8 CPUs online". No printk from a not-yet-online CPU with IRQs off; replace
     deep-b's STARTING-hook printk with a timestamp/state recorded there and printed later by an
     online CPU.
   - deep-b's PSCI progress lines use pm_pr_dbg (silent unless pm_debug_messages): make them
     printed for every deep cycle that is not a clean sleep and for every cycle while a trial plan
     is active (same rule deep-a used), otherwise through the existing log limit. Keep arch/psci
     changes minimal; if a line in psci.c is not needed given the above, drop it.
2. Docs: fix Documentation (sleep-1.md and any other) statements that INFORM is 0x8 or that SYS_SLEEP
   is armed in syscore; describe the new arm-in-.enter order and the cancel path. Do not repeat the
   false claim that 4.9 always calls CPU_SUSPEND after cal_pm_enter (it skips .enter on a pending
   wakeup and runs exynos_wakeup_sys_powerdown with no firmware call, exynos-pm.c:291-323, :368).
3. Tests: extend deep-b's host test for the new log decisions (which lines print when).
4. Build the Image in /mnt/ssd/pa-sol-out with the existing config (check it matches
   /mnt/ssd/r13-sol-out/.config); W=1 clean for touched files.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`; `make -j2`; /mnt/ssd ~1.5 GB free,
no new big dirs. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive greps
over /mnt/ssd; never `git worktree remove`; rm -rf only literal paths you created. No phone; never
type `adb`. Commit with `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
message ending with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Do not push.

## Report (under 20 lines)
Commit, new log lines (exact formats), test results, W=1, Image sha256.
