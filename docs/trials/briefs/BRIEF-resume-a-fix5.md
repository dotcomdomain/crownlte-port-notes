# Brief: resume-a fix round 5 (Sol R4) — three items

Same worktree, out dir and rules as BRIEF-resume-a-followup.md: /mnt/ssd/r13-sol, branch resume-a, HEAD
c3330bec7; one commit; Opus trailer; no push; no phone; never type `adb`. Refresh
/mnt/ssd/int16-tools/ko-sleepu-r18-pre at the end the same safe way as last round (new names, mv,
SHA256SUMS/PROVENANCE last).

1. HIGH NORMAL — s3c2410_wdt.c:1733, watchdog_dev.c:114,174: a core ping rejected just before a
   healthy resume makes the watchdog core schedule its next ping ~40 s out; window close reloads CL0
   with the 30 s timing without rescheduling the worker -> a reset after a SUCCESSFUL resume. Fix: at
   window close, after restoring the runtime timing, make the watchdog core ping/reschedule
   immediately (e.g. watchdog_dev's keepalive path or an explicit kick that resets its last_keepalive
   and hrtimer), or reload CL0 with a count that covers the worker's worst-case next ping; prove
   with a host test that replays exactly this sequence.
2. MED NORMAL — exynos9810-sleep-watch.c:888, exynos9810-sleep.c:1630: after the trial plan finishes,
   a healthy s2idle with no alarm due (user presses Power later) resets at ~80 s. Fix: keep CL0
   counting through s2idle only while the trial plan is running (every s2idle step then has its plan
   alarm); after the plan is done, s2idle behaves as the daily kernel (CL0 stopped in s2idle).
   Deep keep-armed unchanged.
3. HIGH FAULT — exynos9810-sleep-watch.c:377,1147: in the panic notifier the GIC/CPU report runs
   BEFORE the CL0 re-arm; a stalled MMIO read during the report means neither CL0 re-arm nor the
   return to panic() for SWRESET happens. Reorder: CL0 re-arm + proof FIRST, then the report (the
   report may then be lost on a stall, but the phone resets). Same order in the watch's own stage 2
   (check it already is).
Tests for each; W=1; Image rebuilt. Report (under 15 lines): commit, file:line, tests, Image sha256.
