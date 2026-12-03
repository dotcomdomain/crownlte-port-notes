# Review brief: uart-a R2 (fix round 2, narrow)

Read-only code review, done yourself. Same where/rules as BRIEF-review-uart-a-R1.md (same folder).
Review `git diff b0d2996be 91eaecfe6` in /mnt/ssd/r13-sol (branch uart-a; commits 62ab017e6, aac74f7d4,
91eaecfe6). Your R1 findings and the lead's direction: BRIEF-uart-a-fix2.md (same folder).

## Focus
1. R1 items closed? (failed restore -> CAL exit then checked emergency restart at .wake before any
   device resumes, route checked at .prepare (`no-restart-route` refusal); per-controller clock retry;
   fixed 4-controller/17-bank slots; resume_early skip after a complete restore; corrected 20.1 + r19
   pin line; PM task stack first.)
2. NORMAL-path risk the lead wants checked first: the read-back after restore. A GPIO DAT register
   reads back the PIN LEVEL for input pins (and maybe for pins driven by another function), not the
   written value; EINT/function pins, CON_PDN/PUD_PDN registers and any write-1-to-clear or volatile
   bits may also differ. Any such mismatch on a healthy phone would turn EVERY deep sleep into a
   restart. Which registers are compared, with which masks? Is every compared bit guaranteed to read
   back what was written on a healthy SoC? Confirmed or reasoned, with file:line.
3. The emergency restart from .wake: correct on the DAILY DT as well as the trial DT (what the restart
   guard allows, which reset happens, that nothing writes PMIC/NVM, that the phone comes back to
   Lineage), and no false trigger.
4. Stopping rule: report findings that could break a healthy deep cycle, cause a restart on a healthy
   phone, leave the phone dark, or let bad pads run on. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 25 lines.
