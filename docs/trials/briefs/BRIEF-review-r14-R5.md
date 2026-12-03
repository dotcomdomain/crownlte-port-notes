# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R5

You are a code reviewer. Read-only: do not edit, commit, build in, or create files in the worktree.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  Shared 4-core host. If you need a build, use a separate out-of-tree dir you create under
  /mnt/ssd/r14-review-out with `make -j2`, foreground, <= 10 min per call; /mnt/ssd has ~4 GB free,
  so stay under 1.5 GB and remove only that literal dir afterwards. Prefer reading over building.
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
- c4ef89163 PCI: exynos9810: finish Wi-Fi suspend recovery and rebind   (new in this round)
Review `git diff 80f45b2f3 c4ef89163` as a whole, and `git diff 8e29d7e4a c4ef89163` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 95c7afb1...

## History
R2 (c7268c48b) 8 findings; R3 (f3f2aadb4) 6 new; R4 (8e29d7e4a) found R3-2/3/4/6 and R2-1/2/4/6/8
CLOSED, R3-1/R3-5/R2-3/R2-5/R2-7 PARTIAL, plus the findings below. This round (c4ef89163) claims to
fix them.

## Previous review R4 (on 8e29d7e4a) findings that this round claims to fix
1. BLOCKER — PCI_COMMAND memory/bus-master not verified after pci_enable_device()/pci_set_master()
   before host-ready/queues/IRQ/watchdog restart; same in D3hot rollback.
2. SHOULD — dhd_stop() tears down cfg80211 then the guarded off helper returns -EBUSY during the
   system-sleep reservation, discarded; resume could restore a radio whose netdev was closed.
3. SHOULD — a boot-time pci_store_saved_state() failure left no wlan0 to trigger the runtime retry.
4. SHOULD — snapshot retry could cache a failed bridge-window rebuild (verified against itself).
5. SHOULD — DHD rebind after unbind with Wi-Fi off failed (RC down, config gate rejects vendor read).
6. NIT — pch->state endpoint suspend snapshot leaked at detach.
7. NOTE — the series removed the base driver's unconditional PHY isolation update on parent resume.

Coder's claims (verify, do not trust):
1. dhd_pcie_linux.c:1289 reads back PCI_COMMAND after enable and bus mastering; mismatch enters the
   failure path in resume and D3hot rollback.
2. dhd_pcie_linux.c:648,667,814 and wl_android.c:5010 defer an overlapping close to resume or suspend
   unwind; an active radio transition finishes before suspend takes the reservation.
3. pcie-exynos9810.c:1234 retries the boot snapshot once on -ENOMEM.
4. pcie-exynos9810.c:1076,1161 check rebuilt bus numbers and bridge windows against enumerated
   resources before caching the snapshot.
5. dhd_pcie_linux.c:2080 restores radio power, the RC, and assigned BARs before endpoint setup on rebind.
6. dhd_pcie_linux.c:1669 frees the endpoint suspend snapshot at detach.
7. pcie-exynos9810.c:1637 reinstates the PHY isolation update for an RC that stays off.
Series diff vs 80f45b2f3: 11 files +1104/-361; this round: 6 files +202/-18.

## What to do
1. For each R4 finding 1-7 and each earlier finding still PARTIAL (R3-1, R3-5, R2-3, R2-5, R2-7): CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm the items closed in R4 stay closed.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Optionally build with W=1 for the touched files.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT and also
REACH: NORMAL (reachable in ordinary use: Wi-Fi toggles, sleep/wake, roaming, airplane mode) or
FAULT (needs a hardware fault, a failed register write, an allocation failure or a debug unbind), with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
