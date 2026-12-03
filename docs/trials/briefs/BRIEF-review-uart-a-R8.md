# Review brief: uart-a R8 (UART simplify round, final narrow pass before r20)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder). Do not
create files in the worktree. Review `git diff 897bc98cb 26c8e3a8f` in /mnt/ssd/r13-sol (branch uart-a;
7e26b11e5 removes the TX park/drain and the rate guard and adds the startup final-settings read-back at
samsung_tty.c:1554/:1661; 26c8e3a8f sleep-1.md 21.8). The lead's decision and what stays:
BRIEF-uart-a-uart-simplify.md. Also skim `git diff f8a1142e3 26c8e3a8f -- drivers/tty/serial/samsung_tty.c`
for the whole UART change as it now stands.

## Focus
1. The removals are complete (no dangling state, calls, locks or clocks from the park/guard code).
2. The read-back: right registers and bits (it skips UCON RX timeout bits 15:12 on purpose - agree?),
   no false failure on a healthy open at the BT HAL's 115200 and 3 Mbaud, correct failure path.
3. STOPPING RULE (strict): report only (a) anything that breaks BT or any UART, or loses data, in NORMAL
   use beyond the documented mainline-equivalent residual (wake-enabled TX bytes at deep entry), or
   (b) anything that can crash or hang the phone in normal use, or (c) a FAULT path that hangs the phone
   with NO reset (neither genirq, the soft lockup panic route nor CL0). The two documented residuals
   (sleep-1.md 21.5) are accepted by the lead; do not re-report them. Everything else: one line each at
   the end. If nothing meets (a)-(c), APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
