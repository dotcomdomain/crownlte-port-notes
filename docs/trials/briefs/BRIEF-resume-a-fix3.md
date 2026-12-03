# Brief: resume-a fix round 3 (Sol review R2 findings) — aim: last round before r18

Same worktree, out dir and rules as BRIEF-resume-a-followup.md (read it): /mnt/ssd/r13-sol, branch
resume-a, HEAD c91eafed7; new commit(s); Opus trailer; no push; no phone; never type `adb`. Refresh
/mnt/ssd/int16-tools/ko-sleepu-r18-pre at the end. Keep changes minimal and simple; prefer removing
cleverness over adding more.

## Lead decisions
- Budget: the GIC-livelock case (r17) is already caught by softlockup_panic=1 at ~20-24 s (the CPU
  never schedules) and the panic notifier re-arms CL0. So the sleep watch does not need to beat the
  soft lockup. Raise the no-progress budget to 60 s awake (keep the 120 s total cap or raise it to
  180 s; say which) so a slow but recoverable callback (e.g. UFS resume retries with a 10 s
  per-attempt timeout, ufshcd.c:10282,10756) is not reset. This closes R2 #1. Update docs/tests.
- s2idle coverage (R2 #4, owner-delegated decision): in TRIAL builds only (the sleep-watch DT node
  present), keep CL0 counting through s2idle with its 60 s timeout (s2idle plan steps are 15 s with a
  wake alarm; a healthy wake always comes long before 60 s). A missed wake then ends in a CL0 reset
  back to Lineage. Daily behaviour unchanged.

## Fix
- R2 #3 HIGH FAULT (s3c2410_wdt.c:1829,2286): a suspend callback past the ownership check can mask CL0
  after a successful lockless proof and wedge before its undo. Make recovery robust to that: publish
  `rescue` before any write (with the needed barrier), ALWAYS do a final re-assert + proof pass right
  before panic() (and in the panic notifier), not only when the first proof failed.
- R2 #6 HIGH FAULT (:686,945,1818,2351): a delayed deep resume can write runtime timing and reload
  WTCNT before `rescue` is published; recovery then adopts the short settings. Recovery must write its
  own known timing (prescaler, WTDAT, WTCNT reload) unconditionally after publishing `rescue`, and the
  repair for an already-running counter must reload WTCNT too.
- R2 #7 MED FAULT (sleep-watch.c:508,557,634): stack output can overrun the 10 KiB budget. Replace
  sched_show_task() with a bounded stack_trace_save() of a fixed number of frames per task printed in
  one compact line each; account the real printed bytes, stop at the cap.
- Extend the watchdog host test so the injected interleavings let the interrupted writer run between
  publication and proof (the R2 race), and a suspend writer that wedges after masking.

Tests, W=1 clean, Image + DTB rebuilt (DT changes for the s2idle CL0 decision if needed), ko dir
refreshed. Report (under 20 lines): commits, per-item file:line, budget chosen, tests, hashes.
