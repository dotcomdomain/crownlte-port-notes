# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R13 (round 12)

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14: `git diff 7324f8757 162eb5691` (round 12; your R12b
findings 1-5 and the model gaps). Model: tools/testing/crownlte/wifi_radio_model.py.
Your R12b report is summarised in C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-r14-fix12.md.

Coder's claims (verify, do not trust):
- 2: deferred IF_ADD/IF_DEL take RTNL first then dhd_net_if_mutex, never block on RTNL
  (`dhd_deferred_rtnl_lock()` dhd_linux.c:2626 retries and drops the event with a log once a close
  waits for the work; close sets that flag around cancel_work_sync, :2638/:6449); dhd_detach takes
  RTNL before the mutex (:13444). 4.9 vendor has the same cycle (:2730/:2744, :6388).
- 5: an open hitting the sleep gate returns -EBUSY without holding RTNL across sleep but is owed
  (`dhd_radio_open_owe()` :6695); `dhd_radio_close_work()` (:6726) waits for sleep end, does any owed
  off, then dev_open() unless opened/closed meanwhile; at most one attempt per sleep.
- 1: probe drops a saved state whose vendor/device reads all-ones (dhd_pcie_linux.c:2369); BARs
  verified against assigned resources (`dhdpcie_verify_bar()` :1388, used :2394).
- 3: drain completion reported (dhd_pcie.c:2150); on timeout the quiesce (:2172) keeps the RC on
  (`rc_cut_blocked`), disables the IRQ without waiting for DPC; later cut respects it
  (dhd_pcie_linux.c:2849, :2923); cleared by next power-on or a completed drain.
- 4: `cto_prevention` IOVAR returns BCME_UNSUPPORTED on this SoC (dhd_pcie.c:6803); attach keeps CTO
  off (:1621).
- Model: 232 states, 6512 transitions, depth 7, lock wait-for graph without cycles, mutants listed.

Two new behaviours to judge for daily use: (a) a sleep-blocked open brings the netdev up after resume
from a kernel work item although the caller already got -EBUSY (Android HAL/wpa_supplicant
interaction?); (b) after a timed-out drain the RC stays powered with the link down until next Wi-Fi on.

Phone evidence: round 7 (3f6c1d9eb) passed three real s2idle cycles (RC0 power-off/on, link up, no
abort, wlan0 UP). Say whether round 12 can change that sequence.

## Report
APPROVE or CHANGES; findings with severity, NORMAL (ordinary use) or FAULT reach, file:line, one-line
scenario, confirmed or reasoned; status of R12b 1-5. Under 40 lines.
