# Review brief: madera-a R2 (fix round 2, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-madera-a-R1.md (same folder).
Review `git diff 9a271160e f2e75fd6a` in /mnt/ssd/r13-sol (branch madera-a; 2b3fe9919 star-a5.c,
d77e82593 DTS comment, f2e75fd6a sleep-1.md 22). Your R1 findings and the lead's direction:
BRIEF-madera-a-fix2.md.

## Focus
1. R1 items closed? remove drains the check before teardown (star-a5.c:1469) and the check is queued only
   while the card is instantiated (:2390), no deadlock with unbind; BOOT_DONE explanation corrected
   (:2283, DTS, sleep-1.md 22.2); print only after a real SYS_SLEEP (:2398); `unread` on a failed
   IRQ1_CTRL read (:2316).
2. Stopping rule (strict): report only findings that could break audio/jack/codec in normal use, break a
   healthy deep or s2idle cycle, or crash/hang the phone. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 15 lines.
