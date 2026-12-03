# Review brief: uart-a R3 (fix round 3, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder).
Review `git diff 91eaecfe6 8874f3e57` in /mnt/ssd/r13-sol (branch uart-a; commits 53ea3e655 code+tests,
8874f3e57 sleep-1.md 20.7). Your R2 findings and the lead's direction: BRIEF-uart-a-fix3.md.

## Focus
1. R2 items closed? Output-only DAT compare + 3 rewrites, persistent mismatch counted, never a restart,
   resume_early restores that bank (pinctrl-samsung.c:1452, :1523, :1851); 0x41c inhibit refusal
   (exynos9810-diagnostic-restart.c:761); s3c2410wdt_crownlte_backstop_check at .prepare
   (exynos9810-sleep.c:949, s3c2410_wdt.c:2150); CL0 backstop armed before the pad restart
   (exynos9810-sleep.c:1302); RC0 pin line only in a cycle that really went through SYS_SLEEP
   (pcie-exynos9810.c:1747, exynos9810-sleep.c:332); doc 60 s.
2. NORMAL-path checks: can the new .prepare checks refuse deep on a healthy phone (daily DT and trial
   DT)? Can the output DAT compare mis-classify a pin (CON function encoding per bank) and log noise
   every cycle? Is arming CL0 from syscore/.wake context safe (locks, IRQs off)?
3. Stopping rule as R2: report findings that could break a healthy deep cycle, cause a restart on a
   healthy phone, leave the phone dark, or let bad pads run on. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 25 lines.
