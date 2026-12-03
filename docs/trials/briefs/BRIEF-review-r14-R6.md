# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R6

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
- c4ef89163 PCI: exynos9810: finish Wi-Fi suspend recovery and rebind
- c3fa87e76 PCI: exynos9810: close the Wi-Fi sleep fault paths   (new in this round; written by a different coder than earlier rounds)
Review `git diff 80f45b2f3 c3fa87e76` as a whole, and `git diff c4ef89163 c3fa87e76` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 a8b12c0e...

## History
R2-R4 findings are all CLOSED except those listed below. R5 (on c4ef89163) closed R4-1/3/4/6/7,
R3-5, R2-7 and found the four findings below, all REACH: FAULT. This round (c3fa87e76) claims to fix
them. Partial before this round: R4-2, R4-5, R3-1, R2-3, R2-5 (all tied to the R5 findings).

## Previous review R5 (on c4ef89163) findings that this round claims to fix
1. BLOCKER — root port PCI_COMMAND_MASTER not verified after restore (cached is_busmaster can skip
   the rewrite); DHD restarts traffic with upstream DMA blocked.
2. BLOCKER — failed rebind frees `bus` without deregistering the link-down event; link-down work can
   dereference freed memory.
3. SHOULD — a deferred close (kernel close during the reservation) still restarts the datapath
   (host-ready, queues, IRQ, watchdog) before consuming the pending off; same in suspend unwind.
4. SHOULD — failed RC retrain leaves the radio flag and netdev up until userspace recovers.

Coder's claims (verify, do not trust):
1. pcie-exynos9810.c:498-517 ex_verify_root() checks MEMORY and MASTER; MASTER required if the saved
   command had it or cached is_busmaster is true; used by both ex_root_resume_noirq and ex_restore_root.
2. dhd_pcie_linux.c:2346-2360 deregisters the event before dhdpcie_bus_release() on probe failure,
   only if this probe registered it; deregister clears event_reg and cancel_work_sync()s link-down work.
3. dhd_pcie_linux.c:835,902-910,926-935,696-707: the radio mutex is held through both the DHD PCI
   suspend and resume callbacks; at resume a pending off with system sleep calls dhdpcie_skip_resume()
   (collects the RC result, leaves the dongle in D3hot, sets is_linkdown, releases OOB IRQ) and the off
   runs before any host-ready or restart. Side effect: a kernel close arriving during the suspend
   callback waits for it while holding a DHD wakelock, so that suspend may abort once and be retried.
4. dhd_pcie_linux.c:672-691,907,957: a failed sleep callback that leaves the link down queues the radio
   off through the deferred-off path (g_wifi_on false, bus down, radio unpowered); Android sees the same
   HANG; next on runs a full power cycle.
Series diff vs 80f45b2f3: 11 files +1160/-361; this round: 2 files +70/-14.

## What to do
1. For each R5 finding 1-4 and each earlier finding still PARTIAL (R4-2, R4-5, R3-1, R2-3, R2-5): CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Pay particular attention to the new lock scope in finding 3 (radio mutex held across the PCI suspend and resume callbacks: deadlocks with paths that take it from work items, IRQ threads, or the HANG/restart path; lock order against the RC power mutex).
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
