# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R4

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
- 8e29d7e4a PCI: exynos9810: verify the Wi-Fi suspend and resume handoff   (new in this round)
Review `git diff 80f45b2f3 8e29d7e4a` as a whole, and `git diff f3f2aadb4 8e29d7e4a` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 f688f505...

## History
R2 (on c7268c48b) had 8 findings; R3 (on f3f2aadb4) found R2-1, R2-4, R2-6, R2-8 CLOSED and
R2-2, R2-3, R2-5, R2-7 PARTIAL, plus six new findings. This round (8e29d7e4a) claims to fix them:

## Previous review R3 (on f3f2aadb4) findings that this round claims to fix
1. BLOCKER — DHD could restart traffic after an incomplete PCI restore: no check of D0, BARs or the
   BAR1 window before host-ready/queue/IRQ/watchdog restart; PCI core can return success on a refused
   D0; pci_restore_state() has no error return; system resume skipped the root-window verification.
   (Also R2-7: refused D3hot could bypass rollback; refused D0 could make rollback look successful.)
2. BLOCKER — Deep resume after DHD unbind with the RC up: no DHD request, RC left marked EX_LINK_UP,
   root-port resume accessed DBI of a possibly reset controller.
3. SHOULD — Accelerated Wi-Fi-on could consume the system PM request between DHD posting it and
   platform noirq, letting DHD restart while system suspend continued.
4. SHOULD — Readiness loop could start a CFG0 read after its deadline and extend an expired deadline
   on a late RRS.
5. SHOULD — A transient root-snapshot failure made later Wi-Fi starts fail with -ENODATA forever.
6. SHOULD — Root PM domain installed with dev_pm_domain_set() without the device lock.

Coder's claims (verify, do not trust):
1. DHD verifies D3hot and D0 in PMCSR, reads back BARs and the BAR1 window before resuming traffic;
   root resume-noirq verifies bridge windows and passes failures to DHD (dhd_pcie_linux.c:1094,1220,
   pcie-exynos9810.c:512).
2. The parent powers down every active RC in suspend-noirq and retrains it in resume-noirq, also with
   DHD unbound (pcie-exynos9810.c:1514,1532).
3. Ordinary and accelerated Wi-Fi transitions share a guard with the system-sleep reservation; radio
   request during the reservation -> -EBUSY; in-flight radio transition makes system suspend -EBUSY
   (dhd_pcie_linux.c:645,797, wl_android.c:4787,4828).
4. Deadline checked before and after each CFG0 read; only an RRS within the first second can extend
   (pcie-exynos9810.c:653).
5. Snapshot capture retried on the next runtime power-on after rebuilding the enumerated bridge
   windows (pcie-exynos9810.c:1062).
6. Root-port device lock held while checking and installing the PM domain (pcie-exynos9810.c:556).
Series diff vs 80f45b2f3: 10 files +918/-359; this round: 5 files +276/-46.

## What to do
1. For each R3 finding 1-6 and each R2 finding still PARTIAL (2, 3, 5, 7): CLOSED / PARTIAL / OPEN, with file:line evidence. Also confirm R2-1, 4, 6, 8 stay closed.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. User-visible effects of the new -EBUSY returns (Wi-Fi toggle during the suspend reservation, suspend refused during a radio transition): can a Wi-Fi toggle fail visibly or leave Android's Wi-Fi state wrong, and can suspend be blocked repeatedly (battery drain)?
5. Optionally build with W=1 for the touched files.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT, with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the status table. Keep it factual.
