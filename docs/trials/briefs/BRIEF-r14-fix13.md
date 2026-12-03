# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 13

Same hosts, rules, worktree and build dir as C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-r14-fix12.md
(read it). Branch sleep-r14 in /mnt/ssd/r13-sol, HEAD 162eb5691 (round 12). New commit(s) on top.
Commit trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Do not push. No phone.

## Sol R13 findings on 162eb5691
1. BLOCKER NORMAL (R12b-2 remains) — deferred IF_DEL reaches rtnl_unlock() with an unregister
   pending; netdev_run_todo / netdev_wait_allrefs re-takes RTNL while a concurrent wlan0 close holds
   RTNL inside cancel_work_sync() on that work -> deadlock. The abort flag only covers the worker's
   first RTNL acquisition. Refs dhd_linux.c:2642,2804; net/core/dev.c:10808,10927.
   Direction: the close path must never wait (under RTNL) for work that can itself need RTNL at any
   point, including the todo/unregister completion. E.g. close does not cancel_work_sync that work
   under RTNL (mark it stale and let the worker bail, or flush it before taking RTNL where the
   caller allows), or the worker hands the unregister to a context that never blocks a close.
   Extend the lock model to include the netdev_run_todo RTNL re-acquire and refcount wait, and show
   the old round-12 code fails it.
2. SHOULD NORMAL (R12b-5) — the owed open: after -EBUSY an explicit DOWN on the already-down
   interface skips ndo_stop, so the retry stays armed and can power Wi-Fi on and emit RTM_NEWLINK
   after the HAL/wpa_supplicant gave up; the first attempt still waits up to 3 s under RTNL
   (dhd_linux.c:6695,6750,7211; net/core/dev.c:1594,8963; dhd_pcie_linux.c:702).
   Lead direction: REMOVE the kernel-side owed-open retry (the kernel must not bring an interface up
   that userspace was told failed). Instead make a Wi-Fi open win over system sleep, like a user
   wake: an ndo_open that meets the sleep reservation aborts the in-progress suspend (e.g.
   pm_system_wakeup() / a wakeup event so the PM core unwinds before or at the next abort check),
   waits for the reservation to be released by the resume/abort path (bounded; never across a
   completed suspend, since a frozen system cannot be inside ndo_open), then opens normally. Only if
   that cannot work, return -EBUSY fast (no multi-second wait under RTNL) and say why. Check what the
   4.9 vendor driver does on an open during suspend and mention it.
3. BLOCKER FAULT (R12b-3) — first drain times out, devreset still unmaps BARs before checking
   MASTER; a successful MASTER readback bypasses rc_cut_blocked so host stop cuts power under a
   surviving context; a failed readback with the link up can leave endpoint DMA live while
   dhd_prot_reset() frees buffers before REG_ON low (dhd_pcie.c:5784,5811,5831,5837;
   dhd_pcie_linux.c:2913,2923; wl_android.c:4976). Make rc_cut_blocked authoritative on every cut
   path, and do not free DMA buffers while MASTER may still be set and the endpoint powered (REG_ON
   low first, or keep buffers until MASTER clear is confirmed).
4. SHOULD FAULT (R12b-3) — a later system suspend can cut an RC that the timeout left powered: the
   endpoint skips its busy check after dongle_reset and the host powers down any RC not in
   EX_LINK_DOWN (dhd_pcie_linux.c:957; pcie-exynos9810.c:1640,1664). Honour rc_cut_blocked (or an
   equivalent parent-side state) in system suspend too.
R13 also notes: R12b-1 was partly mis-stated (pci_update_resource already rewrote the saved BARs);
keep your defensive fix. Model gaps named: atomic open retry, fallback-only drain outcome, lock
graph without todo re-acquire. Fix the model for all of them, with mutants.

## Report (under 30 lines)
Commits, per-finding fix with file:line, 4.9 note for 2, model results, W=1, Image sha256, and
whether the healthy s2idle sequence (RC0 off -> on -> link up, wlan0 UP) is unchanged.
