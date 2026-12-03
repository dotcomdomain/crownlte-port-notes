# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 6

You are the coder for this round. Continue the existing branch; do not start over.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  4 shared cores: `make -j2`, each build in the foreground, at most 10 min per call (repeat if needed;
  never background a build and end your turn).
- Work only under /mnt/ssd. It has ~4 GB free: create nothing big. Keep /dev/shm use tiny.
  NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. `rm -rf` only literal paths you created.
- Reference (read-only): 4.9 vendor kernel of the phone's daily OS, /root/crownlte-hid-kernel.

## Where
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD c3fa87e76 (on c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the c4ef89163 Image (sha 95c7afb1...) is packed for a phone test and kept elsewhere; the
Image now in /mnt/ssd/r13-sol-out (a8b12c0e = c3fa87e76) may be overwritten.

## Review R6 on c3fa87e76: CHANGES
c3fa87e76 (previous round) fixed R5-1 (root MASTER check) and R5-2 (event deregistration on failed
rebind) cleanly: keep those. Its handling of R5-3 (deferred close) and R5-4 (auto power-off after a
failed retrain) introduced new problems, below. R5-3 and R5-4 were FAULT-only (they need a kernel
caller closing the netdev while userspace is frozen, or a failed RC retrain).

1. BLOCKER · NORMAL (reviewer's tag) — Deferred close leaves resume with a freed OOB wakeup source.
   During the sleep reservation dhd_stop() queues the off then destroys wl_intrwake
   (dhd_linux.c:6470,6511,17430); the destroy macro unregisters without clearing the pointer
   (dhd_linux_priv.h:504). Resume takes the new skip branch and calls dhdpcie_release_oob() while the
   bus still reports DHD_BUS_SUSPEND (dhd_pcie_linux.c:930,705,1525); the OOB unlock dereferences the
   freed source at dhd_linux.c:17275.
2. BLOCKER · FAULT — Automatic power-off after a failed retrain can corrupt live station lists. With a
   hotspot client attached, a resume failure queues HANG work and immediately runs devreset through
   deferred off (dhd_pcie_linux.c:1546,957,685). Devreset calls dhd_clear(), which zeroes and reinits
   the station pool while interface lists still point into it (dhd_pcie.c:5724, dhd_linux.c:13468,1286).
   Ordinary close removes those entries first (dhd_linux.c:6373). The forced off also leaves dhd->up and
   IFF_UP set until a separate close.
3. SHOULD · NORMAL — A close waiting on the radio mutex can still lose to datapath restart: dhd_stop()
   tears down cfg80211 and clears `up` before the off helper publishes radio_off_pending
   (dhd_linux.c:6339,6347,6470, dhd_pcie_linux.c:649). If resume already owns the mutex it sees no
   pending off and restarts host-ready/queues/IRQ/watchdog. A close overlapping suspend can likewise be
   invisible to the post-D3-ACK unwind (dhd_pcie.c:7135, restart block 7307-7368).
4. SHOULD · NORMAL — Skipping DHD resume does not keep the endpoint in D3hot: PCI core can put the
   endpoint in D0 and restore its saved bus-master bit before DHD checks the pending off
   (pci-driver.c:585,988, pci.c:1923). DHD dropped the PCI enable reference at suspend, so the off path
   can skip clearing bus mastering and reset DMA-backed rings before RC shutdown
   (dhd_pcie_linux.c:1200,2628, dhd_pcie.c:5705-5730).
5. SHOULD · FAULT — Two boot snapshot allocation failures still leave no in-boot recovery path: after
   one retry the RC powers down and returns the error; the WLAN platform probe lowers REG_ON and fails,
   so DHD skips registration and the runtime rebuild has no radio to trigger it
   (pcie-exynos9810.c:1241-1281, dhd_custom_exynos.c:235-255, dhd_linux.c:13556-13565).

Reviewer's notes: lock order radio mutex -> RC power mutex -> config lock -> DBI lock, no reverse
acquisition found. A Wi-Fi-on that reaches the reservation returns -EBUSY and dhd_open() surfaces it
as a visible open failure without retry (dhd_pcie_linux.c:657, dhd_linux.c:6742-6761).

## Direction from me (project lead)
- Prefer SIMPLER over more machinery. The series is already +1160/-361.
- For 1, 3, 4 (close overlapping the system-sleep window): strongly consider replacing the
  deferred-close/skip-resume machinery with: a close (or open) that finds the system-sleep reservation
  held WAITS until system resume has finished with the radio (a completion/wait on the reservation,
  not -EBUSY), then runs the ordinary close/open path unchanged. Userspace is frozen in that window,
  so only kernel callers can get there; they can wait. Make sure no PM callback itself can end up
  waiting on its own reservation (deadlock), and that a waiting kernel thread cannot block the freezer
  (it is either not freezable or waits freezably). If you keep the deferred design instead, fix 1, 3, 4
  fully and justify why.
- For 2: do not run devreset from the resume failure path. Go back to the c4ef89163 behaviour (mark
  link down + HANG; Android's Wi-Fi HAL restart does an ordinary close/open), plus only what is needed
  for a consistent kernel state without touching station lists. Reverting a previous-round change is
  fine; say so in the report.
- For 5: let the WLAN platform/DHD registration survive a snapshot failure so a later power-on can
  retry (or retry at the first Wi-Fi on), with the RC left safely off meanwhile.
- If the -EBUSY open failure goes away with the wait design, say so.

All other findings from R2-R6 are CLOSED; keep them closed.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD c3fa87e76.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff c3fa87e76 --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
