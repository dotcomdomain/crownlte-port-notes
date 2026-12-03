# Review brief: madera-a R1 (codec reset pin sleep state for deep sleep)

Read-only code review, done yourself. Exynos 9810 (crownlte) Linux 6.12 port for the owner's phone.
gekko (Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): worktree /mnt/ssd/r13-sol, branch madera-a.
Review `git diff 26c8e3a8f madera-a`: 2e86b9cce (pinctrl hog on PERIC0 pinctrl@10430000 in
exynos9810-crownlte-romram-audio-a3.dtsi setting only CON_PDN=3, PUD_PDN=0 on gpg1-0, the codec reset
pin), 77c64098a (star-a5.c a5_deep_irq_line: one read-only line per deep resume), 9a271160e
(sleep-1.md section 22 with the diagnosis). Task brief: C:\Users\Patrick\tools\trial-romram-20261104\
BRIEF-deep-madera-irq.md. r20 evidence (read-only, device data: quote kernel lines only):
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r20-run-20261126-144748\. New DTB in
/mnt/ssd/r13-sol-out/exynos9810-crownlte-romram-v23a-int16-sleepu.dtb (decompile with dtc if useful;
r20's DTB is /mnt/ssd/int16-tools/ko-sleepu-r20 or the r20 pack).
Rules: read-only; no kernel builds; dtc/fdtdump into a fresh /tmp dir you remove afterwards is fine; no
phone access; never type `adb`. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no
recursive greps over /mnt/ssd (inside the worktree is fine); never `git worktree remove`; do not create
files in the worktree.

## Focus
1. Diagnosis: no PDN state on gpg1-0 -> codec reset in SYS_SLEEP -> BOOT_DONE unmasked after reset ->
   IRQ_NONE -> nobody cared; try 1's 0 ms wake was WAKEUP_STAT bit 31, not madera. Agree? Check the 4.9
   DT reference and the r20 timestamps.
2. The hog: does it really apply to gpg1-0 on 6.12 (hog on the controller node, pinctrl core claim, the
   samsung PDN property names/values for 9810 banks, no conflict with reset-gpios ownership by the madera
   driver or with the pad save/restore of uart-a), and does it change nothing else (no other pin's
   function/pull/PDN, no effect in s2idle or normal run time)? Compare the decompiled DTBs.
3. star-a5.c diagnostic: read-only, safe context (resume path, regmap/clock state, locking), bounded.
4. Stopping rule: report findings that could break audio/jack/codec in normal use, keep the codec reset
   in deep, break a healthy deep or s2idle cycle, or hang/crash the phone. Others one line each. If none,
   APPROVE.

## Report
APPROVE or CHANGES; findings with severity, NORMAL/FAULT, file:line, one-line scenario, confirmed or
reasoned. Under 20 lines.
