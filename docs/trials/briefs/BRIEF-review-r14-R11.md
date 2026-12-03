# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R11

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
- c8254b1a3 PCI: exynos9810: close the Wi-Fi sleep release and unbind windows
- 596e5aff6 PCI: exynos9810: refuse Wi-Fi on during unbind, verify MASTER on every close   (new in this round)
Review `git diff 80f45b2f3 596e5aff6` as a whole, and `git diff c8254b1a3 596e5aff6` for what changed
(8 files +82/-136). The commit message holds the coder's lock-ordering argument per fix.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 cd76d843...
The 3f6c1d9eb Image is packed for an attended phone test; this round is not packed yet.

## History
R10 (on c8254b1a3) closed R9-1 (deferred worker), R9-3a/3b, R9-5; earlier closures stand.
R8-6/R7-4/R5-4 OPEN by lead decision (4.9 parity). R10 findings:
1. BLOCKER · FAULT — Wi-Fi could reopen during PCI unbind (dhd_open ignored radio_close_detaching);
   dhd_detach could dev_close() again after INTx and bus locks were gone.
2. BLOCKER · FAULT — the early forced close could reset DMA rings before MASTER was verified.
3. SHOULD · NORMAL — round-9 stale-vif delete-before-create could hit wlan0's flow rings or
   mis-complete a pending IF_ADD.
4. SHOULD · NORMAL — stale record single-slot / lost; retained vif blocks same-name recreation.
5. SHOULD · FAULT — devreset IOVAR checked the gate without claiming it.
6. SHOULD · FAULT — failed REG_ON low write still completed the close in software.

Lead decision for 3/4: REMOVE the stale-vif bookkeeping. Keep: an IF_DEL that fails because sleep held
the bus does not set iface_op_failed/memdump/HANG at that moment and sets the force flag (next off
cycles REG_ON). A later colliding create takes the existing vendor IF_ADD-failure -> HANG -> HAL
restart path (self-healing; 4.9 sends HANG immediately on any IF_DEL failure with the bus suspended).
Do NOT re-raise "recreation fails until Wi-Fi restarts / one HANG then recovery" as a finding unless
it can fail to recover.

Coder's claims for 596e5aff6 (verify, do not trust):
- 1: dhd_open() returns -ENODEV once radio_close_detaching is set, read under radio_close_lock
  (dhd_linux.c:7083-7095); every caller is an ndo_open under RTNL (other caller chain is dead code),
  so dhd_detach's dev_close always finds wlan0 down (comment dhd_linux.c:13221).
- 2: MASTER readback + RC-off fallback in one place, dhdpcie_disable_device() (dhd_pcie_linux.c:
  2803-2817), reached by every close through dhd_bus_devreset() before the ring reset; PCI remove
  calls it too (:1878); master_unsafe removed; failed resume still clears MASTER at once (:1674).
- 3/4: record, delete-before-create and two struct fields removed; sleep-caused IF_DEL failure
  handling kept (wl_cfg80211.c:2685-2697); colliding create -> existing IF_ADD failure HANG (~2499-2512).
- 5: dhdpcie_bus_radio_claim() (dhd_pcie.c:4923) takes dhdpcie_radio_begin() for the whole set-IOVAR
  in dhd_bus_iovar_op() (:5000-5007) for devreset and pcie_suspend; BCME_BUSY on gate timeout or held
  datapath; dhd.h stubs let wl_android wrappers and dhdpcie_sleep_held() be deleted; nothing inside
  the driver issues these IOVARs, so the non-recursive gate mutex cannot self-deadlock.
- 6: a failed forced power-off leaves g_wifi_accel_on set (wl_android.c:4830-4834) and the force flag
  set; the next accelerated on redoes the power-off first and refuses the on if it fails again
  (:4794-4800).

## What to do
1. For each R10 finding 1-6 and each earlier finding still PARTIAL/OPEN: CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Focus: (a) the gate claim around devreset/pcie_suspend IOVARs: lock order vs RTNL, the ioctl path's own locks and the PM callbacks, no self-deadlock; (b) the consolidated MASTER readback in dhdpcie_disable_device: every close and remove reaches it before any ring reset or DMA free, and the RC-off fallback is safe in every caller's context; (c) the stale-vif removal left no dangling users; (d) the refused-open path during detach and the REG_ON retry logic cannot leave Wi-Fi stuck off permanently in ordinary use.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Overall judgement: compared with 3f6c1d9eb (packed for the attended phone test), is 596e5aff6 safer for daily use? Name the worst NORMAL-reach risk each still has, and say which should go on the phone first. Also say plainly whether the remaining issues justify another round or should be left for phone evidence.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a debug unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
