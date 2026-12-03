# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 9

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD d7aea8cc3 (on 3f6c1d9eb, b2a4b08ea, c3fa87e76, c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the 3f6c1d9eb Image (sha 280d9039...) is packed for an attended phone test (int16-sleepu-r15)
and kept elsewhere; the Image in /mnt/ssd/r13-sol-out may be overwritten.

## Review R9 on d7aea8cc3: CHANGES
CLOSED now: R8-5, R2-7, R8-2 for the hotspot-only case; everything closed earlier stays closed.
R8-6/R7-4 stays OPEN by decision (4.9 parity). Findings:

1. BLOCKER · FAULT — PCI remove dismantles the bus before it stops the deferred-close worker.
   dhdpcie_bus_release() marks the bus down, frees INTx and deinitializes bus locks before calling
   dhd_detach(), which sets the detaching flag and cancels the worker. An unbind while the datapath
   is held can race a worker that passed its RTNL check and restarts the datapath on resources being
   torn down. (dhd_pcie.c:2250-2274, dhd_linux.c:6581-6595, 13153-13157)
2. BLOCKER · FAULT — The MASTER readback / RC-off fallback is bypassed on unbind. After a failed
   resume with MASTER still set, unbind with wlan0 already down skips the close; detach frees DMA
   buffers before the PCI remove tail disables the device. Dongle isolation is enabled and the
   release helper's FLR fallback is a no-op. (dhd_pcie_linux.c:1615-1626, 1826-1839, 2337-2339,
   dhd_linux.c:13165-13175, 13492-13495, dhd_msgbuf.c:3783-3816, dhd_pcie.h:899)
3. SHOULD · NORMAL — A close can time out after the resume/rollback tail sampled off_owed == false
   and before the reservation drops; the tail then publishes DHD_BUS_DATA and restores queues and
   IRQs ahead of the owed close. Even when the hold wins, the close restores the full datapath
   (host-ready, TX queues, INTx, watchdog) before __dhd_stop() takes ndev_op_sync and starts
   teardown. (dhd_pcie_linux.c:669-689, 999-1013, dhd_pcie.c:6966-7006, 7427-7432,
   dhd_linux.c:6569-6572)
4. SHOULD · NORMAL — IF_DEL can still turn a healthy wake into HANG when a vif is removed while STA
   stays up: a socket-owner cleanup under RTNL during the reservation; the close leaves STA up so no
   off is owed; IF_DEL on the suspended bus returns -ENODEV and sets iface_op_failed; resume then
   treats the bus as failed. (net/wireless/core.c:339-367, dhd_linux.c:7908-7922,
   dhd_common.c:1456-1473, wl_cfg80211.c:2680-2701, 3968-3988, dhd_pcie_linux.c:1656-1669)
5. SHOULD · FAULT — Unbind can cancel the only consumer of an owed close while wlan0 is down; the
   owed bit is global and survives removal, so a rebind inherits it. If removal happens during the
   reservation, release depends on the old driver's PCI resume callback; remove has no release of
   its own. (dhd_pcie_linux.c:664-667, 980-1015, 1822-1852, dhd_linux.c:13153-13175,
   drivers/pci/pci-driver.c:1014-1037)
6. SHOULD · FAULT — The pcie_suspend IOVAR bypasses the held-state check and enters legacy resume;
   after a successful system resume consumed the endpoint snapshot it can return -ENODATA and
   report HANG on a healthy link. The devreset IOVAR also bypasses the gate and can reset the bus
   leaving datapath_held set. (dhd_common.c:3061-3071, dhd_pcie.c:6220-6231, 6514-6520,
   7041-7048, dhd_pcie_linux.c:1342-1346)
Also from R9: a failed REG_ON write is discarded by the power-off helper (cycle unverified on that
fault path); a hotspot still active makes __dhd_stop skip the reset and leave the force flag set.

## Direction from me (project lead)
This is round 9 of this series. Each round has added machinery. Prefer changes that REMOVE windows
over ones that add more state, and keep the diff small. Write the interleaving argument per fix in
the commit message.
- 3 (first part): close the late-mark window at its source. Make the reservation's release phase
  atomic with respect to the close timeout: e.g. once the resume/rollback tail has started (flag set
  under the gate lock), a waiting close no longer times out but waits for the imminent release
  (bounded by the tail itself), or the tail samples off_owed under the same lock the close uses to
  mark it, so the two cannot interleave. Pick one and argue it.
  (second part): when a close performs an owed off from the held state, restart only what teardown
  needs (bus DATA state and the IRQ for firmware messages) — no netif TX queue wake, no watchdog —
  and take ndev_op_sync before that restart if the ordering allows; or show why the full restart is
  harmless because wlan0 is already !IFF_UP.
- 4: an IF_DEL that fails because the bus is held by system sleep (whatever the owed state) must not
  set iface_op_failed / memdump / HANG. Make the firmware state consistent after resume: either
  retry the firmware interface delete once the bus is back (no new thread machinery if avoidable),
  or mark the firmware interface stale so the next radio off cycles REG_ON and the next IF_ADD of
  that interface does not collide. Say which, and what the user sees.
- 1, 2, 5: at the very start of PCI remove (before any bus teardown): set detaching, wake waiters,
  cancel_work_sync the worker, release a reservation this instance holds, clear/own the owed state
  per instance (not a global surviving rebind), and if MASTER is not confirmed clear (or
  master_unsafe), power the RC off before any DMA buffer is freed.
- 6: refuse the pcie_suspend and devreset IOVARs with -EBUSY while the reservation is held or the
  datapath is held.
- REG_ON write failure: propagate/log it so the cycle is not silently assumed.
Do not touch the parent PCIe driver unless a fix requires it.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD d7aea8cc3.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff d7aea8cc3 --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
