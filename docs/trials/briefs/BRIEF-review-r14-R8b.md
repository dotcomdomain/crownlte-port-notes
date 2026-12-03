# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R8 (second attempt)

You are a code reviewer doing a source-reading review of a power-management change in a Wi-Fi driver. Read-only: do not edit, commit, build in, or create files in the worktree. Work by reading code only; do not write test programs or reproduction scripts. Note: one finding was already noted by a previous attempt and should be confirmed or refuted: a timed-out close defers to work that runs after DHD releases the reservation, so resume can restart the datapath before that close runs.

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
- 3f6c1d9eb PCI: exynos9810: bound the Wi-Fi sleep wait to radio power changes   (new in this round)
Review `git diff 80f45b2f3 3f6c1d9eb` as a whole, and `git diff b2a4b08ea 3f6c1d9eb` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 280d9039...

## History
R7 (on b2a4b08ea) closed R6-1/2/4/5 and R3-5 and found four issues (below). This round (3f6c1d9eb)
claims to fix 1-3 and keeps 4 as is (4.9 parity). Still PARTIAL before this round: R6-3, R5-3, R4-2,
R2-3, R2-7 (tied to R7 findings); R5-4 OPEN (= R7-4).

## Previous review R7 (on b2a4b08ea) findings
1. BLOCKER · NORMAL — a Wi-Fi interface close could deadlock system suspend (cfg80211 worker closing
   a socket-owned vif holds RTNL and waits on the reservation while async wiphy_suspend waits for RTNL).
2. SHOULD · NORMAL — the close wait started after cfg80211/netdev teardown (NETDEV_GOING_DOWN etc.).
3. BLOCKER · FAULT — a failed endpoint restore could leave bus mastering on into ring teardown.
4. SHOULD · FAULT — failed RC retrain leaves Wi-Fi logically on until the HAL recovers.

Coder's claims (verify, do not trust):
- Radio-power paths enumerated: primary wlan0 dhd_open/dhd_stop (wl_android_wifi_accel_on/off),
  static swlan0 open (via dhd_open) and the swlan0 stop that calls dhd_stop(primary); other vifs'
  ndo_open/ndo_stop return immediately. Realistic post-freeze caller: cfg80211 rfkill block work
  (system_wq, holds RTNL). HANG worker's dev_close needs IFACE_HANG_FORCE_DEV_CLOSE (not set).
- 1: only dhd_open/dhd_stop take the gate (dhd_linux.c:6533,6996; wrappers removed :7156). Wait bounded
  at 3 s (dhdpcie_radio_begin, dhd_pcie_linux.c:667); after one timeout every radio change in the same
  sleep window fails at once; flag cleared at reservation end (:736). wl_android on/off returns -EBUSY on
  timeout (wl_android.c:4767); timed-out open -EBUSY. Timed-out close leaves DHD up across sleep and
  queues work on system_unbound_wq (:6551) that waits lock-free for the reservation end
  (dhd_pcie_linux.c:706) then runs the ordinary close under RTNL if wlan0 is still down; a later open
  cancels it. Work init after the dhd_info memset (:8475), cancelled at start of dhd_detach (:13106).
- 2: netdev notifier at priority 1 (before cfg80211) takes the gate on NETDEV_GOING_DOWN
  (dhd_linux.c:7896, registered :13649) for wlan0, and swlan0 only when that close will close wlan0
  (:7871); released at end of ndo_stop (:7038,:7051,:7156) or at NETDEV_DOWN when unregistration replays
  a close without ndo_stop. Covers the post-D3-ACK unwind ordering.
- 3: dhdpcie_clear_master() (dhd_pcie_linux.c:1557) from dhdpcie_resume_failed() (:1573), used by every
  resume failure and failed-D3hot rollback; clears bus mastering, resets is_busmaster; no-op when config
  access is refused; memory decode left on (is_linkdown keeps DHD off the BARs).
- 4: unchanged; 4.9 (dhd_pcie_linux.c:1388-1397 in /root/crownlte-hid-kernel bcmdhd) also only sends
  HANG and relies on the HAL. Accept as daily-OS parity unless you find a concrete harm.
Series diff vs 80f45b2f3: 12 files +1354/-372; this round: 5 files +212/-47.

## What to do
1. For each R7 finding 1-4 and each earlier finding still PARTIAL/OPEN (R6-3, R5-3, R5-4, R4-2, R2-3, R2-7): CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Focus: (a) the gate taken in NETDEV_GOING_DOWN is always released exactly once on every interface-down path (normal close, close of several devices, unregister); (b) the lifetime of the deferred close work relative to driver detach and to a later open; (c) whether the 3 s bound guarantees that system suspend always makes forward progress.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Overall judgement: compared with c4ef89163 (round 4, already packed for a phone test), is 3f6c1d9eb safer for daily use? Name the worst NORMAL-reach risk each one still has, and say which you would put on the phone first.
6. Optionally build with W=1 for the touched files.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a debug unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
