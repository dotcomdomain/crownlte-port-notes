# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R12 (second attempt)

You are a code reviewer doing a source-reading review of a power-management change in a Wi-Fi driver. Read-only: do not edit, commit, build in, or create files in the worktree. Work by reading code only; do not write test programs or reproduction scripts. A previous attempt noted one item to confirm or refute: a deferred completion-timeout (CTO) recovery path, outside the model, may still run after a forced Wi-Fi close; check whether it is enabled in this build and how it is ordered against the close and driver teardown.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  Shared 4-core host. /mnt/ssd has only ~2 GB free: do NOT build anything and create no files there.
- NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. Keep /dev/shm use tiny. Never type `adb` in any command (no phone access of any kind).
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
- 596e5aff6 PCI: exynos9810: refuse Wi-Fi on during unbind, verify MASTER on every close
- 7324f8757 PCI: exynos9810: make the Wi-Fi off end clean, quiesce before RC cuts   (new in this round)
Review `git diff 80f45b2f3 7324f8757` as a whole, and `git diff 596e5aff6 7324f8757` for what changed
(11 files +1028/-37, of which ~714 lines are a new host model tools/testing/crownlte/wifi_radio_model.py).
Read the model as source; do not run anything. The commit message holds the coder's lock-ordering argument per fix.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 07f9b4c9...
The 3f6c1d9eb Image is packed for an attended phone test; this round is not packed yet.

## History
R11 (on 596e5aff6) closed R10-1, R10-3, R9-1/5, R9-3a/3b, R9-4. R8-6/R7-4 OPEN by decision (4.9 parity),
but recovery after a failed retrain must work (R11-1). Stale-vif decision stands (a colliding create
takes the vendor IF_ADD-failure -> HANG -> HAL restart path; do not re-raise as such). R11 findings:
1. BLOCKER · NORMAL — Wi-Fi stays off after the HAL restart: sticky iface error failed a good off,
   retry read config of a powered-off RC, MASTER fallback set is_linkdown, opens exited before
   clearing it; also broke failed-retrain recovery.
2. SHOULD · FAULT — pcie_suspend ioctl published DHD_BUS_BUSY_IN_DHD_IOVAR before claiming the gate.
3. BLOCKER · FAULT — remove's MASTER fallback could cut the RC with hotspot datapath live.
4. SHOULD · FAULT — rebind inherited the global g_wifi_accel_on.

Coder's claims for 7324f8757 (verify, do not trust):
- R11-1: off returns only the REG_ON-low result (wl_android.c:4941); confirmed REG_ON low calls
  dhd_net_radio_off_done() (dhd_linux.c:24250) clearing sticky errors, is_linkdown/CTO/read_shm
  (dhd_pcie.c:11800), force flag and accel state; failed REG_ON low sets force+accel so the next on
  redoes the off. New exynos_pcie_rc_power() (pcie-exynos9810.c:1302, PARENT DRIVER TOUCHED) lets the
  off check RC power before config access; dhd_bus_devreset(TRUE) marks link-down first when the RC is
  off or link lost (dhd_pcie.c:~5745); dhdpcie_disable_device() (dhd_pcie_linux.c:2836) reads MASTER
  back only when the RC is up; probe/remove presence checks (:1960/:1973/:2334) and the failed-resume
  MASTER clear (:1712) check the RC first. Power-on still clears is_linkdown itself.
  Remaining: pci_disable_device() still runs when the RC is not up (enable count must drop); the RC
  refuses that config access before hardware.
- R11-2: dhdpcie_bus_radio_claim() (dhd_pcie.c:4943) withdraws DHD_BUS_BUSY_IN_DHD_IOVAR while waiting
  for the gate and sets it again once held.
- R11-3: remove closes every DHD netdev (swlan0 and other vifs) before wlan0 (dhd_linux.c:6613); a
  needed fallback first runs dhdpcie_bus_quiesce_for_rc_off() (dhd_pcie.c:2157): publish is_linkdown,
  stop TX, wait for busy contexts, stop IRQ and DPC, then cut.
- R11-4: accel state per instance (dhd_info_t.wl_accel_on, accessors dhd_linux.c:24223).
- Model: 192 states, 2654 transitions, all sequences to depth 7 (saturation); liveness "one HAL
  restart brings Wi-Fi up once hardware works", no config/BAR access with RC not up, no RC cut under
  live datapath users; mutants caught; several single mutants declared equivalent (redundant clears).
  Excludes the sleep gate / owed-off logic and R11-2.

## What to do
1. For each R11 finding 1-4 and each earlier finding still PARTIAL/OPEN: CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Focus: (a) does the model faithfully mirror the code it cites (spot-check at least 5 transitions against the C), and does its liveness property really hold in the code, including failed-retrain recovery; (b) the new parent-driver exynos_pcie_rc_power(): locking and context (can it be called from every caller's context, races with the parent's own power transitions and system-sleep handoff); (c) the busy-bit withdraw/re-set in dhdpcie_bus_radio_claim vs every reader of DHD_BUS_BUSY_IN_DHD_IOVAR; (d) dhdpcie_bus_quiesce_for_rc_off: can it wait forever or race the DPC/TX it stops; (e) per-instance accel state: every former user of g_wifi_accel_on converted, nothing reads a freed instance.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Overall judgement: compared with 3f6c1d9eb (packed for the attended phone test), is 7324f8757 safer for daily use? Name the worst NORMAL-reach risk each still has, and say which should go on the phone first. Also say plainly whether the remaining issues justify another round or should be left for phone evidence.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a driver unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.

## New hardware evidence (2026-11-25 17:06, for context only)
Round 7 (3f6c1d9eb, pack int16-sleepu-r15) ran on the phone: 3 real s2idle suspends (20-29 s each,
woken early by an RTC alarm), each with `RC0 suspend-noirq power-off (DHD request 1)`, resume-noirq
power-on, endpoint readiness 100-107 ms, link up; no SError/abort/refused config access; none of the
r15 "must not appear" lines; wlan0 stayed UP. Deep sleep was not reached. Round 11 changes the same
paths, so say whether any round 8-11 change could alter that observed sequence.
