# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R14 (round 13)

You are a code reviewer doing a source-reading review of a power-management change in a Wi-Fi
driver and its PCIe host driver. Read-only: do not edit, commit, build in, or create files in the
worktree. You may run the host model (python3, read-only, output to stdout) but write no files.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  Shared 4-core host; /mnt/ssd has ~1.5 GB free: do NOT build anything and create no files there.
- NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. Keep /dev/shm use tiny. Never type `adb` in any
  command (no phone access of any kind).
- Reference (read-only): 4.9 vendor kernel of the phone's daily OS, /root/crownlte-hid-kernel.

## What to review
Worktree /mnt/ssd/r13-sol, branch sleep-r14: `git diff 162eb5691 94fea6bc2` (round 13, your R13
findings 1-4). Model: tools/testing/crownlte/wifi_radio_model.py (you may run it, stdout only).
Round-13 brief with your R13 findings and the lead's directions: BRIEF-r14-fix13.md (same folder).

Coder's claims (verify, do not trust):
- R13-1: IF_ADD/IF_DEL run on their own work item `dhd_if_event_work()` (dhd_linux.c:2815), RTNL then
  dhd_net_if_mutex; the todo step at its rtnl_unlock runs with nobody waiting on it; close drops
  queued events instead of waiting (`dhd_if_event_drop()` :2667, called :6491); only PCI remove and
  dhd_detach cancel it, without RTNL (:2681, :6691).
- R13-2: owed-open retry removed (open/close-work back to round-11 form, :7186, :6735); an ndo_open
  meeting the sleep reservation calls pm_system_wakeup() and waits up to 1 s for release
  (dhd_pcie_linux.c:697/724), else -EBUSY at once (sleep still aborted). Reservation is taken after
  tasks freeze. 4.9 vendor has no gate at all (open races bus suspend).
- R13-3: every drain decides rc_cut_blocked (dhd_pcie.c:2153); mirrored to the RC driver
  (dhdpcie_bus_set_cut_blocked dhd_pcie_linux.c:1747, exynos_pcie_hold_cut pcie-exynos9810.c:1363):
  RC skips power-off, refuses a cycling power-on (:1219) and suspend (:1671); MASTER checked before
  unmap, BARs kept mapped while blocked (dhd_pcie.c:2219, :5915/:5979); REG_ON low before freeing
  rings when MASTER not confirmed clear (dhd_pcie_linux.c:3011, dhd_pcie.c:2240), rings kept if
  that fails (:2271, :6030); remove likewise; dhd_detach leaks rather than frees (dhd_linux.c:13663).
- R13-4: DHD suspend re-drains a held cut even with Wi-Fi off and refuses sleep while a context
  remains (dhd_pcie_linux.c:995); RC refuses too.
- Model: 404 states, 44288 transitions, depth 9; lock graph incl. todo re-acquire; round-12 design
  deadlocks in it; mutants listed in the coder report.

Judge for daily use: the sleep abort by a Wi-Fi open (can a stuck opener keep the phone awake?),
leaked rings on detach (bounded?), refused suspend while a cut is held (can it block sleep for
long in ordinary use?).

Phone evidence: round 7 (3f6c1d9eb) passed three real s2idle cycles. Say whether round 13 can
change that healthy sequence.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned; status of R13 1-4. Under 40 lines.
