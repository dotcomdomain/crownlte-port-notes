# Review brief: wakewin-a R1 (deep wake status raised inside the entry window)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch wakewin-a.
Review `git diff 1c6c5ccf5 wakewin-a`: 31809196a (read-only window instrumentation: wake status at each
step from the .prepare_late clear to the call, one line per deep cycle from .wake; BT UART pad / host
wake levels at the call; UART stop line extended), ecf237e03 (DAILY fix: samsung-bcm43xx-bt drives
BT_WAKE low at .suspend and high again at .resume when the chip is powered, as 4.9's bcm43xx.c did),
41e48ed52 (TRIAL-ONLY: on the sleepu plan's deep retry only, WAKEUP_MASK 0x644 |= 0x18, restored at
syscore resume and .wake), cfacf5b64 (sleep-1.md section 25). Task brief:
C:/Users/Patrick/tools/trial-romram-20261104/BRIEF-deep-wake-window.md. r23 evidence (read-only; device
data: quote kernel lines only): C:/Users/Patrick/tools/trial-romram-20261104/int16-sleepu-r23-run-20261126-230939/.
Earlier rounds: BRIEF-review-wakeclr-a-R1.md/R2.md (same dir). 4.9 references as cited in sleep-1.md 20-25.
Rules: read-only; no kernel builds; no device access of any kind. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd (inside the worktree is fine); never `git
worktree remove`; do not create files in the worktree.

## Focus
1. The BT_WAKE fix (daily code): does it match 4.9's behaviour (K49 bcm43xx.c), and is it safe for
   normal Bluetooth use: s2idle as well as deep, a transfer or connection active at suspend (audio,
   HID), BT powered off/on during suspend, rfkill, aborted suspend (.resume balanced), the HCI/serdev
   driver's own suspend ordering relative to this platform driver, and the chip's ability to wake the
   host through host wake (unarmed on 6.12 - does lowering BT_WAKE make missed BT events worse)?
2. The trial-only mask: can it ever run outside the sleepu trial plan (gate, build config, daily
   Image), is 0x644 restored on every path (abort at any step, resume, error), and is masking 0x18 for
   one 15 s trial safe (RTC, power key, watchdog unaffected)?
3. Instrumentation: read-only, bounded, no prints with IRQs off, no risk to the window it measures
   (timing added around CPU-down/CAL arming).
4. Diagnosis: agree BT_WAKE high is the prime suspect? Anything better?
5. Stopping rule: only findings that could break Bluetooth in normal use, lose a needed wake, keep
   deep sleep from completing, break a healthy s2idle or deep cycle, let trial-only code act in daily
   use, or hang/crash the phone block approval. Others one line each. If none, APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
