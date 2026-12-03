# Review brief: wakewin-a R2 (BT_WAKE for deep, trial mask restore)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wakewin-a.
Round 2: review `git diff cfacf5b64 wakewin-a` (9f9bdd05d BT_WAKE low at .suspend_noirq / high at
.resume_noirq, deep only; 788114c85 trial-only 0x644 save/restore with checked write and read-back;
2816d8ff3 UMSTAT read dropped; 6c5a69dd2, 7096257a1 sleep-1.md 25) against your R1 findings (R1 brief
C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-review-wakewin-a-R1.md; fix brief
BRIEF-wakewin-a-fix2.md, same dir; lead decisions there), then the whole `git diff 1c6c5ccf5 wakewin-a`
once more for anything round 2 broke. Evidence and references as in the R1 brief.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. R1 items closed? (TX drained before BT_WAKE falls and BT_WAKE high before any TX restarts; s2idle
   untouched; noirq GPIO write safe; abort/resume balanced; trial 0x644 restored to the saved value on
   every path; UMSTAT gone.)
2. Deep-only BT_WAKE low: any normal-use Bluetooth regression across a deep cycle (connection kept,
   audio/HID resuming, BT toggled around suspend) given host wake is still unarmed (known, next item)?
3. Strict stopping rule: only findings that could break Bluetooth in normal use, lose a needed wake,
   keep deep sleep from completing, break a healthy s2idle or deep cycle, let trial-only code act in
   daily use, or hang/crash the phone block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
