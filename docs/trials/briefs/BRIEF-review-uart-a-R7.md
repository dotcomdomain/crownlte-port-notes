# Review brief: uart-a R7 (UART fix round 3, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder). Do
not create files in the worktree (two empty files `pm` and `poll` appeared there during an earlier
round, probably from a shell redirect; they were removed). Review `git diff 828f37b6e 897bc98cb` in
/mnt/ssd/r13-sol (branch uart-a; e8f33d601 driver+tests, 897bc98cb sleep-1.md 21.2/21.7). Your R6
findings and the lead's direction: BRIEF-uart-a-uart-fix3.md.

## Focus
1. R6 items closed? prints after unlock (samsung_tty.c:2690, and the ops test's lock check); tx_empty
   waits for TXE (:1267, :1287); context_lost only after a real SYS_SLEEP cycle (:219); per-port rate
   guard (:1115-1162, :1178; limit 160343/s at 3 Mbaud; its two hardware assumptions: UFCON RX code 3
   >= 8 bytes, RX timeout >= 8 idle frames - check them against what the tree/4.9 sources say);
   failed port no re-save (:2733), reopen rebuilds UCON/UFCON and verifies (:1609, :1661), set_termios
   read-back (:2149).
2. NORMAL path: could the rate guard ever trip on real BT traffic (any baud the BT stack uses, TX bursts,
   flow control toggling)? Could the TXE wait stall suspend in normal use? Console in s2idle/deep OK?
3. Stopping rule as before: findings that could break BT or any UART in normal use, leave a storm path
   that hangs the phone, crash or hang the phone, or lose data. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 25 lines.
