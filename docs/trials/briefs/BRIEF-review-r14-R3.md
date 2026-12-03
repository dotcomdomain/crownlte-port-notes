# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R3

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
- f3f2aadb4 PCI: exynos9810: finish the DHD power-cycle handoff   (new in this round)
Review `git diff 80f45b2f3 f3f2aadb4` as a whole, and `git diff c7268c48b f3f2aadb4` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 5f390ba8...

## Previous review R2 (on c7268c48b) findings that this round claims to fix
Blockers:
1. Accelerated Wi-Fi off (radio off via runtime path) was misreported as a link failure after system sleep.
2. Readiness deadline after reset ~280 ms, below the PCI core's 1 s; must be reset-relative and handle RRS.
3. A failed resume half-recovered and then restarted datapath/IRQ in DHD.
Shoulds:
4. 45 ms IRQ-off iATU busy-wait under locks; program CFG0 once.
5. Runtime power-on opened config before restoring the root snapshot; gate config until root restore and propagate failures.
6. Stale link-down work (DOWN_TRY) could act on a later link generation.
7. A DHD suspend failure after the endpoint's D3 ACK was not rolled back.
Nit:
8. Cut churn.

The coder's summary of its fixes (claims, verify them, do not trust them):
- DHD tracks suspend ownership per bus; normal and accelerated radio-off stay off across sleep;
  Wi-Fi-on owns the next restart via devreset or runtime-resume path.
- First CFG0 read waits >= 100 ms after link-up; deadline 1 s from PERST# release, 5 s on explicit
  RRS; RRS visibility read back; completion timeout verified enabled.
- System resume consumes the parent's result before DHD bus-error checks; one shared failure path
  releases OOB, reports hang, retires DHD's IRQ reference, leaves queues/watchdog stopped.
- Fixed CFG0 iATU region programmed before downstream config opens; power-off drains in-flight config
  under the same lock.
- Runtime power-on restores root snapshot and verifies bus numbers, MEM window, memory decode before
  opening config; errors reach carddetect/devreset before firmware download.
- Link-down work checks link generation under the power mutex; teardown invalidates pending events;
  two LTSSM samples confirm loss.
- Post-D3-ACK suspend error rolls the endpoint back locally; failed rollback takes the quiesced path;
  parent shutdown request posted only after endpoint suspend succeeds.
- Refused reads return all ones with one deferred log per power cycle; drops pre_scan, the
  hibernation wrapper and native runtime-PM signature changes. Net +329 lines.

## What to do
1. For each of R2 findings 1-8: CLOSED / PARTIAL / OPEN, with file:line evidence.
2. Look for regressions and new defects: locking (power mutex vs config lock vs IRQ context, lock
   order, sleeping in atomic), error paths, every suspend/resume/runtime-PM ordering (system s2idle
   and deep, Wi-Fi off before sleep, Wi-Fi on during sleep, accelerated off, Wi-Fi toggled during
   resume), driver unbind/remove, and that nothing changes behaviour for a build without Wi-Fi in use.
3. Daily-driver lens: Wi-Fi must keep working across hundreds of sleep cycles; no path may leave the
   RC powered off with Wi-Fi reporting on, or hang the system.
4. Optionally build with W=1 for the touched files.

## Report (under 90 lines)
Verdict APPROVE or CHANGES. Then numbered findings, each tagged BLOCKER / SHOULD / NIT, with
file:line, the concrete failing sequence, and whether you confirmed it by reading code paths end to
end or it is reasoned. Then the 1-8 status table. Keep it factual.
