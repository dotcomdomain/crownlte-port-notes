# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 12

You are the coder for this round. Continue the existing branch; do not start over.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  4 shared cores (two other coders build too): `make -j2`, each build in the foreground, at most 10
  min per call (repeat if needed; never background a build and end your turn).
- Work only under /mnt/ssd. It has ~1.5 GB free: create nothing big, no extra build dirs. Keep
  /dev/shm use tiny. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No
  recursive greps over all of /mnt/ssd. Never run `git worktree remove`. `rm -rf` only literal paths
  you created. Do not touch /mnt/ssd/r13-opus, /mnt/ssd/pa-sol or their out dirs (other coders).
  No phone access; never type `adb`.
- Reference (read-only): 4.9 vendor kernel of the phone's daily OS, /root/crownlte-hid-kernel.
- Commits: `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
  message ending with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
  Do not push.

## Where
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD 7324f8757 (round 11). Build dir /mnt/ssd/r13-sol-out
(`make O=/mnt/ssd/r13-sol-out -j2 Image`). Read `git log 80f45b2f3..HEAD`, the code, and the host
model tools/testing/crownlte/wifi_radio_model.py before changing anything. Series context: see
BRIEF-r14-fix11.md "Where".

## Phone evidence (r15 = round 7, 3f6c1d9eb, 2026-11-25)
Three real s2idle suspends, each: `RC0 suspend-noirq power-off (DHD request 1)`, resume-noirq
power-on, endpoint readiness ~100 ms, link up; no SError/abort/refused config access; wlan0 stayed
UP. Deep sleep not reached yet. Keep that sequence working.

## Sol R12b findings on 7324f8757 (fix all; NORMAL items first)
2. BLOCKER NORMAL — close vs deferred IF_DEL deadlock: an IF_DEL without a matching pending cfg80211
   op goes to the deferred worker, which (dynamic vif) takes dhd_net_if_mutex and can wait for RTNL
   in unregister_netdev(); a concurrent primary close (incl. the owed close after resume) holds RTNL
   and takes the same mutex before removing vifs. Refs: wl_cfg80211.c:2766-2795,3680-3725;
   dhd_linux.c:2734-2762,6382-6403,6643-6656,7895-7898,16746-16750. Also present in 3f6c1d9eb; check
   whether the 4.9 vendor tree has the same cycle and say so, but fix it either way (daily driver).
5. SHOULD NORMAL — sleep collision makes a Wi-Fi enable fail visibly: ndo_open during the
   reservation waits 3 s under RTNL then returns -EBUSY, netdev stays down, no retry queued
   (dhd_linux.c:7106-7127; dhd_pcie_linux.c:676-709,803-814,960-999). Make an enable that collides
   with system sleep complete after resume (or wait for the sleep transition to finish, without
   holding RTNL across suspend), never a silent failure; repeated -EBUSY on suspend while a datapath
   is held must stay bounded.
1. BLOCKER FAULT — suspend while unbound overwrites the saved endpoint header with all-ones (the
   Exynos guard returns ~0 to pci_save_state), so rebind rejects the correct BARs and a failed probe
   powers the RC off again (pci-driver.c:887, pci.c:1859,3236, pcie-exynos9810.c:435-457,
   dhd_pcie_linux.c:2334-2365,2599-2603). Make rebind independent of a poisoned saved state (e.g. do
   not save/restore an unbound, powered-off endpoint's config, or verify BARs against assigned
   resources rather than the saved header).
3. SHOULD FAULT — MASTER fallback cuts the RC after a failed (timed-out) drain (dhd_pcie.c:2129-2164,
   9759-9814; dhd_linux_tx.c:403-421; dhd_linux.c:14084-14098; dhd_pcie_linux.c:2873-2876): on drain
   timeout do not cut the RC while a user may be active; choose the safe outcome and log it.
4. SHOULD FAULT — CTO recovery work across a power cycle if `cto_prevention` is enabled at runtime
   (dhd_pcie.c:1094-1126,1237-1254,1619-1635,6778-6780,12133-12163; wl_android.c:12000-12006;
   dhd_linux.c:6403,13591,23746-23778; dhd_linux_wq.c:181-206,269-284): flush/cancel the queued CTO
   work (not only the running one) before any radio power-off, or refuse enabling CTO at runtime in
   this build; say which.
Model gaps the reviewer named (update wifi_radio_model.py): failed retrain leaves the bus in SUSPEND
(model has DATA), drain completion is not implied by publication, PCI core PM while unbound. Keep
the liveness property and add mutants for the new fixes.

## Report (under 30 lines)
Commits, per-finding fix with file:line, 4.9 parity note for finding 2, model results (states,
transitions, liveness, mutants), W=1 clean, Image sha256.
