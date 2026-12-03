# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R10

You are a code reviewer doing a source-reading review of a power-management change in a Wi-Fi driver. Read-only: do not edit, commit, build in, or create files in the worktree. Work by reading code only; do not write test programs or reproduction scripts.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  Shared 4-core host. /mnt/ssd has only ~2 GB free: do NOT build anything and create no files there.
- NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. Keep /dev/shm use tiny.
- Reference (read-only): 4.9 vendor kernel that runs the phone's daily OS, /root/crownlte-hid-kernel
  (drivers/pci/host/pcie-exynos-host-v1.c or similar; DHD under drivers/net/wireless/bcmdhd*).

## Context
Linux 6.12 port to a Samsung Galaxy Note9 (Exynos 9810). Goal: a reliable daily-driver kernel.
Problem being fixed: during system suspend the Broadcom DHD Wi-Fi driver powered the Exynos PCIe
root complex off; then pci_pm_suspend_noirq -> pci_save_state read config space of the (unbound)
root port 00:00.0 and took a synchronous external abort (ESR 0x96000410). 4.9 wraps root config
access (exynos_pcie_rd/wr_own_conf) and retrains at resume-noirq.

Worktree /mnt/ssd/r13-sol, branch sleep-r14. Base of the series: 80f45b2f3 (sleep-r13 UFS fix,
already approved and hardware-confirmed; not in scope). Commits under review:
- 65c73c6f1 PCI: exynos9810: keep root config accessible across system sleep
- c7268c48b PCI: exynos9810: defer Wi-Fi RC shutdown to system noirq
- f3f2aadb4 PCI: exynos9810: finish the DHD power-cycle handoff
- 8e29d7e4a PCI: exynos9810: verify the Wi-Fi suspend and resume handoff
- c4ef89163 PCI: exynos9810: finish Wi-Fi suspend recovery and rebind
- c3fa87e76 PCI: exynos9810: close the Wi-Fi sleep fault paths
- b2a4b08ea PCI: exynos9810: make Wi-Fi open and close wait out system sleep
- 3f6c1d9eb PCI: exynos9810: bound the Wi-Fi sleep wait to radio power changes
- d7aea8cc3 PCI: exynos9810: perform the owed Wi-Fi off before any restart
- c8254b1a3 PCI: exynos9810: close the Wi-Fi sleep release and unbind windows   (new in this round)
Review `git diff 80f45b2f3 c8254b1a3` as a whole, and `git diff d7aea8cc3 c8254b1a3` for what changed
(7 files +286/-42). The commit message holds the coder's lock-ordering argument per fix.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 248b5c6c...
The 3f6c1d9eb Image is packed for an attended phone test; this round is not packed yet.

## History
R9 (on d7aea8cc3) closed R8-5, R2-7 and R8-2 for the hotspot-only close; earlier closures stand.
R8-6/R7-4/R5-4 OPEN by lead decision (4.9 parity). R9 findings:
1. BLOCKER · FAULT — PCI remove dismantled the bus (bus down, INTx freed, locks deinit) before
   dhd_detach stopped the deferred-close worker.
2. BLOCKER · FAULT — unbind after a failed resume with MASTER still set bypassed the RC-off fallback;
   detach freed DMA buffers first.
3. SHOULD · NORMAL — a close could time out after the resume/rollback tail sampled off_owed == false;
   and a close performing an owed off restored the full datapath (host-ready, TX queues, INTx,
   watchdog) before __dhd_stop took ndev_op_sync.
4. SHOULD · NORMAL — IF_DEL of a vif removed while STA stays up during the reservation returned
   -ENODEV, set iface_op_failed and turned a healthy resume into HANG.
5. SHOULD · FAULT — owed bit global, survived unbind/rebind; remove had no reservation release.
6. SHOULD · FAULT — pcie_suspend / devreset IOVARs bypassed the held state.
Also: failed REG_ON low write was discarded.

Coder's claims for c8254b1a3 (verify, do not trust):
- R9-3a: the resume/rollback tail calls dhdpcie_sleep_release_begin() (dhd_pcie_linux.c:719, called
  dhd_pcie.c:7454), which samples off_owed and sets `releasing` in one section under the radio mutex
  (the lock a close marks owed under). After that a waiting close in __dhdpcie_radio_begin
  (dhd_pcie_linux.c:676) no longer times out or marks owed; it waits for the release, which the tail
  bounds (the tail takes neither RTNL nor anything a close holds). Cleared in
  dhdpcie_end_system_sleep (:822).
- R9-3b: the held datapath is restarted inside __dhd_stop after ndev_op_sync (dhd_linux.c:6303), only
  bus state, D0 inform/host-ready and IRQs (no TX queue wake, no watchdog; restart_datapath(.., full),
  dhd_pcie.c:6966, :7065); full restart only if a hotspot keeps the radio up and the reset is skipped.
- R9-4: reservation is now a generation counter (odd while held), replacing the bool.
  _wl_cfg80211_del_if takes a mark before the delete; a failure while a sleep held the bus at any
  point since, or with an off owed, is treated as sleep-caused (wl_cfg80211.c:2737): no
  iface_op_failed/memdump/HANG; force flag set so the next off cycles REG_ON. If the host dropped the
  interface, its bssidx+MAC are kept (:2353); the next interface creation first deletes that firmware
  interface if the MAC still matches (:2368, called :2425). Not covered (self-reported): a non-P2P,
  non-static STA/AP vif stays on the host until Wi-Fi off; recreating it under the same name fails
  (no HANG) until then.
- R9-1/2/5: dhdpcie_remove_quiesce() (dhd_pcie_linux.c:1860) runs first in PCI remove (:1914):
  detaching flag + wake + cancel_work_sync (dhd_radio_close_cancel, dhd_linux.c:6585; reused by
  dhd_detach :13200); releases a reservation this instance holds and marks link-down if suspend ran
  without resume; performs the owed off or closes wlan0 if up and clears owed
  (dhd_radio_close_for_remove, dhd_linux.c:6610); clears MASTER with readback, else RC off +
  link-down before any DMA free.
- R9-6: pcie_suspend and devreset IOVARs return BCME_BUSY while the reservation or a held datapath
  owns the bus (dhd_pcie.c:6023, :6203, :6522).
- REG_ON low failure logged and returned (wl_android.c:4977); accel_on still powers on, logs unverified.
- Behaviour notes: unbind with wlan0 up now closes before bus teardown; "bus master not confirmed off,
  RC off before teardown" also logs on a normal unbind with Wi-Fi off (RC already off).

## What to do
1. For each R9 finding 1-6 and each earlier finding still PARTIAL/OPEN: CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Focus: (a) the `releasing` wait: is it truly bounded, can a close holding RTNL now wait on a tail that needs RTNL or a lock the close holds (deadlock), is releasing always cleared; (b) the generation-counter replacement of the reservation bool: every former user still correct; (c) the stale-vif bookkeeping: can the deferred firmware delete hit the wrong interface or leak; (d) dhdpcie_remove_quiesce: lock order vs the device lock, RTNL taken under the device lock (is that the normal order for PCI remove?), no double close, no use after free; (e) whether the restart inside __dhd_stop is safe for every caller of __dhd_stop.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Overall judgement: compared with 3f6c1d9eb (packed for the attended phone test), is c8254b1a3 safer for daily use? Name the worst NORMAL-reach risk each still has, and say which should go on the phone first. Also say plainly whether the remaining issues justify another round or should be left for phone evidence.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a debug unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
