# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R9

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
- d7aea8cc3 PCI: exynos9810: perform the owed Wi-Fi off before any restart   (new in this round)
Review `git diff 80f45b2f3 d7aea8cc3` as a whole, and `git diff 3f6c1d9eb d7aea8cc3` for what changed
(7 files +295/-101). The commit message holds the coder's lock-ordering argument per fix.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 9e651300...
The 3f6c1d9eb Image is packed for an attended phone test; this round is not packed yet.

## History
R8 (on 3f6c1d9eb) closed R7-1 and confirmed R6-*, R5-1/2, R4-*, R3-*, R2-1/2/4/5/6/8 closed. R8 findings:
1. SHOULD · NORMAL — resume restarted the datapath (DHD_BUS_DATA, queues, IRQs) before a timed-out
   deferred close ran; same on a successful post-D3-ACK rollback.
2. SHOULD · NORMAL — a timed-out swlan0 (hotspot) close ran firmware-interface deletion while DHD was
   suspended; -ENODEV set iface_op_failed, turning a healthy resume into HANG.
3. BLOCKER · FAULT — dhdpcie_clear_master() had no readback and cleared the software flag anyway; the
   later close reset DMA rings with bus mastering possibly still on.
4. BLOCKER · FAULT — debug unbind vs deferred close: cancel_work_sync under the device lock while the
   worker waits for a release that needs the device lock; detach's dev_close could queue after cancel.
5. SHOULD · FAULT — a failed swlan0 reopen could clear radio_close_owed via dhd_open's "already up"
   shortcut and lose the pending close.
6. SHOULD · FAULT — failed retrain leaves Wi-Fi logically on (4.9 parity, kept by lead decision).
Still PARTIAL after R8: R7-2/R4-2, R7-3, R6-3/R5-3, R2-3/R2-7; OPEN by decision: R7-4/R5-4 (= R8-6).

Coder's claims for d7aea8cc3 (verify, do not trust):
- radio_close_owed moved into the radio gate (dhdpcie_radio_off_owed(), dhd_pcie_linux.c:719); set by a
  close that fails the gate (under RTNL + radio mutex), cleared by the close that later runs.
- 1: resume tail split into dhdpcie_bus_restart_datapath (dhd_pcie.c:6942); while an off is owed,
  system resume and successful post-D3-ACK rollback call dhdpcie_bus_hold_datapath (:7428, :7023):
  endpoint D0, bus state SUSPEND, IRQ/queues/watchdog stopped, OOB IRQ and wake source registered.
  Only the close performing the off restarts it (dhdpcie_bus_resume_held :7037 from dhd_stop,
  dhd_linux.c:6548). Suspend while held returns -EBUSY (dhd_pcie_linux.c:911).
- 2: NETDEV_GOING_DOWN notifier marks the off owed as soon as its gate fails (dhd_linux.c:7943), before
  cfg80211 teardown; IF_DEL failure while owed skips iface_op_failed/memdump/HANG (wl_cfg80211.c:2688).
  Beyond the brief: the close performing an owed off sets wl_accel_force_reg_on to cycle REG_ON (with
  WLAN_ACCEL_BOOT an ordinary close only puts firmware in D3 and firmware missed the leave/delete).
- 3: dhdpcie_clear_master reads back; false on failed access, all-ones or MASTER still set
  (dhd_pcie_linux.c:1598); failure sets master_unsafe (:1621); close retries, then logs once and powers
  the RC off before dhd_bus_devreset resets rings (:2720).
- 4: dhd_detach sets radio_close_detaching under radio_close_lock, wakes waiters, then cancel_work_sync
  (dhd_linux.c:13154); worker's wait returns on the flag and it re-checks before/after RTNL (:6581); never
  takes the device lock; dhd_stop checks the flag and queues under the same lock (:6537).
- 5: dhd_open performs an owed off before its "already up" shortcut (:7026); a static-interface failure
  with the primary down re-marks the off owed and queues the work (:7133).
- Self-reported gaps: an unbind while the datapath is held tears down with it held (no deadlock).
  Behaviour: next Wi-Fi on after a deferred close does a full power cycle (~1-2 s slower); suspend is
  refused (-EBUSY) for the few ms the datapath is held; shared INTx stays disabled until the worker runs.

## What to do
1. For each R8 finding 1-6 and each earlier finding still PARTIAL/OPEN: CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Focus: (a) the held-datapath state: can anything other than the owed close leave it (another resume, runtime PM, HANG, rmmod, a second suspend attempt), can suspend be refused repeatedly (battery), does the OOB wake still work; (b) the REG_ON cycle added beyond the brief: correct and safe when Wi-Fi is off, on, or in hotspot mode; (c) the detaching flag and lock: no deadlock, no queue after cancel, no use after free; (d) gate/owed flag released or cleared exactly once on every path.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Overall judgement: compared with 3f6c1d9eb (packed for the attended phone test), is d7aea8cc3 safer for daily use? Name the worst NORMAL-reach risk each still has, and say which should go on the phone first.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a debug unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
