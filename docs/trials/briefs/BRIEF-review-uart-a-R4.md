# Review brief: uart-a R4 (fix round 4, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder).
Review `git diff 8874f3e57 f8a1142e3` in /mnt/ssd/r13-sol (branch uart-a; eb95f90f7 code+tests,
f8a1142e3 sleep-1.md 20.8). Your R3 findings and the lead's direction: BRIEF-uart-a-fix4.md.

## Focus
1. R3 items closed? Post-release masked DAT retry in syscore before any device resume
   (exynos9810-sleep.c:1594, pinctrl-samsung.c:1638, :1491); no resume_early pad write for the four
   controllers after a complete restore (pinctrl-samsung.c:1944); residual logged, no restart.
2. NORMAL path: a healthy cycle touches nothing extra; s2idle unchanged; context of the new syscore call
   (IRQs off, no sleeping, clocks).
3. Stopping rule as R3: report findings that could break a healthy deep cycle, cause a restart on a
   healthy phone, leave the phone dark, or let bad pads run on undetected. Others one line each. If none,
   APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
