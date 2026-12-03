# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 8

You are the coder for this round. Continue the existing branch; do not start over.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  4 shared cores: `make -j2`, each build in the foreground, at most 10 min per call (repeat if needed;
  never background a build and end your turn).
- Work only under /mnt/ssd. It has ~1.8 GB free: create nothing big, no extra build dirs. Keep /dev/shm use tiny.
  NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. `rm -rf` only literal paths you created.
- Reference (read-only): 4.9 vendor kernel of the phone's daily OS, /root/crownlte-hid-kernel.

## Where
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD 3f6c1d9eb (on b2a4b08ea, c3fa87e76, c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the 3f6c1d9eb Image (sha 280d9039...) is packed for an attended phone test (int16-sleepu-r15)
and kept elsewhere; the Image in /mnt/ssd/r13-sol-out may be overwritten.

## Review R8 on 3f6c1d9eb: CHANGES
R7-1, R6-*, R5-1/2, R4-*, R3-*, R2-* (except as below) are CLOSED; keep them closed.

1. SHOULD · NORMAL — Resume restarts a datapath whose close is already pending. On timeout,
   dhd_stop() queues work and returns success, so net core clears IFF_UP. The worker waits for the
   reservation to end, but DHD first sets DHD_BUS_DATA, restarts queues and enables interrupts; only
   then does the PCI resume callback release the reservation. Same ordering on a successful
   post-D3-ACK rollback. Needs a radio-owning close to hit the timeout. (dhd_linux.c:6533,
   net/core/dev.c:1637, dhd_pcie.c:7307,7339, dhd_pcie_linux.c:932,959,973)
2. SHOULD · NORMAL — A timed-out hotspot close can turn a healthy resume into a Wi-Fi recovery. The
   notifier falls through on timeout. With swlan0 owning the radio, its stop runs firmware-interface
   deletion before reaching the deferred dhd_stop(primary). While DHD is suspended the
   interface_remove ioctl can return -ENODEV; the deletion error path can set iface_op_failed, which
   makes PCI resume reject an otherwise healthy link and report HANG. A socket-owned swlan0 gives a
   kernel-worker path through nl80211/cfg80211. (net/wireless/nl80211.c:4509,20301,
   net/wireless/core.c:339, dhd_linux.c:7135,7900, wl_cfg80211.c:3124,2683, dhd_common.c:482,1457,
   dhd_pcie_linux.c:1613)
3. BLOCKER · FAULT — Failed restore can still leave bus mastering on into DMA teardown. If PCI core
   restores PCI_COMMAND.MASTER and DHD fails before taking an enable reference, the new helper tries
   to clear the bit but ignores the write result, does no readback, and clears the software flag
   anyway. The later close skips pci_disable_device() (enable count 0) and resets the DMA rings
   before powering off the host. (drivers/pci/pci-driver.c:972, dhd_pcie_linux.c:1557,2662,
   dhd_pcie.c:5705,5724,5730)
4. BLOCKER · FAULT — Deferred close can deadlock a debug unbind during suspend. An unbind
   overlapping the reservation can hold the PCI device lock and reach cancel_work_sync() while the
   close worker waits for reservation release; DHD resume needs that device lock to release it. If
   cancellation runs first, detach's own dev_close() can queue the work afterwards, and detach can
   then free the work's owner. (drivers/base/dd.c:1272,1292, drivers/base/power/main.c:1041,
   dhd_pcie_linux.c:706,1778, dhd_pcie.c:2272, dhd_linux.c:13106,13123)
5. SHOULD · FAULT — A failed swlan0 reopen can discard a pending close. dhd_static_if_open() first
   calls dhd_open(primary), which can succeed through the "already up" shortcut and clear
   radio_close_owed; if firmware-interface creation then fails, both netdevs can stay down with DHD
   up and no close pending. (dhd_linux.c:6560,6654,7003,7101, wl_android.c:13339)
6. SHOULD · FAULT — Failed retrain leaves Wi-Fi logically on pending HAL recovery. Reviewer
   confirmed this is 4.9 parity (vendor dhd_pcie_linux.c:1390). KEEP AS IS; nothing to do.
Also noted (no change needed unless trivial): net core sends all GOING_DOWN events of a batched
close before any ndo_stop; no ordinary phone path batches both DHD netdevs.

## Direction from me (project lead)
Rounds 5 and 6 regressed (freed wake source; RTNL deadlock). Change as little as possible, and for
every fix write the interleaving argument (who holds what, in which order) in the commit message.
- 1: while a deferred radio close is pending, system resume (and the successful post-D3-ACK
  rollback) must not restart the datapath (no DHD_BUS_DATA, queue start, IRQ enable, watchdog).
  Either perform the pending off from resume's context once it is safe (no RTNL needed?), or keep
  the bus quiesced and let the worker perform the off right after the reservation is released.
  The OOB wake source must stay valid through resume either way (that is what round 7 fixed).
- 2: the firmware-interface deletion of a radio-owning close that timed out must not mark the
  interface operation failed (iface_op_failed) when the reason is that the bus is held by system
  sleep: the radio is about to be powered off by the deferred close anyway. Pick the smallest
  correct place (skip the firmware ioctl when the bus is reserved and a radio close is owed, or
  do not set iface_op_failed for that case) and show that a healthy resume then stays healthy.
- 3: after clearing PCI_COMMAND.MASTER read it back. Only clear the software flag when the readback
  shows MASTER clear. If the write/readback fails or MASTER stays set, the later close must not
  touch the DMA rings before the RC is powered off / link is down (power off first, or refuse ring
  reset and log once). A read of all-ones counts as failure.
- 4: make remove safe against the worker: before cancel_work_sync(), set a "detaching" flag and
  wake the worker's wait so it returns without touching DHD; never queue the close work once
  detaching is set (check and queue under the same lock). The worker must not need the device lock.
- 5: clear radio_close_owed only after the whole static-interface open succeeds; on any later
  failure restore it (or run the owed close).
- Keep 6 as is (4.9 parity). No new machinery beyond what these need.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD 3f6c1d9eb.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff 3f6c1d9eb --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
