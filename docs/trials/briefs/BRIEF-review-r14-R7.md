# Review brief: sleep r14 PCIe/Wi-Fi suspend fix, re-check R7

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
- c3fa87e76 PCI: exynos9810: close the Wi-Fi sleep fault paths
- b2a4b08ea PCI: exynos9810: make Wi-Fi open and close wait out system sleep   (new in this round)
Review `git diff 80f45b2f3 b2a4b08ea` as a whole, and `git diff c3fa87e76 b2a4b08ea` for what changed.
Built Image: /mnt/ssd/r13-sol-out/arch/arm64/boot/Image sha256 5d884824...

## History
R6 (on c3fa87e76) closed R5-1, R5-2, R4-5, R3-1, R2-5 and found five issues; two of them were
regressions introduced by c3fa87e76's deferred-close and auto-power-off handling. Still PARTIAL
before this round: R5-3, R5-4, R4-2, R2-3, R3-5 (all tied to R6 findings). This round (b2a4b08ea)
replaces the deferred-close machinery with a wait design and reverts the auto power-off.

## Previous review R6 (on c3fa87e76) findings that this round claims to fix
1. BLOCKER · NORMAL — deferred close left resume with a freed OOB wakeup source (skip branch).
2. BLOCKER · FAULT — auto devreset after failed retrain corrupted station lists (hotspot clients).
3. SHOULD · NORMAL — a close waiting on the radio mutex could lose to the datapath restart.
4. SHOULD · NORMAL — skipping DHD resume did not keep the endpoint in D3hot.
5. SHOULD · FAULT — two boot snapshot failures left no in-boot recovery path.

Coder's claims (verify, do not trust):
- 1/3/4: deferred-close machinery removed (radio_off_pending, skip-resume branch, its OOB release,
  wl_android_wifi_off_deferred, -EINPROGRESS/-EBUSY returns). One radio mutex, a wait queue, a
  "sleep reserved" flag and an in-progress open/close count (dhd_pcie_linux.c:643-712). Open/close
  incl. static interfaces go through dhd_netdev_op() (dhd_linux.c:6277,6541,6974,7109,7115) and wait
  while system sleep holds the radio, then run the ordinary path. Suspend callback waits for in-flight
  open/close before reserving (:838); released at :906 (failed suspend) and :944 (resume). Wi-Fi on/off
  entry points wait instead of failing (wl_android.c:4767 and callers); the -EBUSY open failure is gone.
- Deadlock/freezer argument: no PM callback opens/closes/powers the radio; reservation exists only
  between DHD suspend and resume (after freeze, before thaw), so only freezer-exempt tasks can wait.
  Open/close hold RTNL while waiting; coder checked with llvm-nm that no device PM callback takes RTNL
  except cfg80211 wiphy suspend/resume, and on PCIe the wiphy has no parent device so it resumes after
  DHD (sync) or independently (async).
- 2: reverted to c4ef89163 behaviour (mark link down, release OOB wake source, re-enable IRQ, HANG;
  no devreset; queues stay stopped, watchdog off); next dhd_stop forces a full power-off.
- 5: if the RC fails after the endpoint was enumerated, the WLAN platform probe succeeds with
  WLAN_REG_ON low and RC off (dhd_custom_exynos.c:248-261); DHD registers and its probe powers the
  radio, retrying the snapshot. Failure before enumeration still fails the probe.
Series diff vs 80f45b2f3: 11 files +1187/-370; this round vs c3fa87e76: 7 files +127/-109.

## What to do
1. For each R6 finding 1-5 and each earlier finding still PARTIAL (R5-3, R5-4, R4-2, R2-3, R3-5): CLOSED / PARTIAL / OPEN, with file:line evidence. Confirm everything closed earlier stays closed. Pay particular attention to the wait design: RTNL held while waiting on the sleep reservation (any resume-path code that needs RTNL before DHD resume runs: netdev notifiers, cfg80211, IPv6/addrconf, bridge/tethering, wakeup sources), workqueue or kthread callers that may be freezable, the HANG worker calling close, and whether a wait can outlive a failed suspend and never be woken.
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
