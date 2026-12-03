# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 7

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD b2a4b08ea (on c3fa87e76, c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the c4ef89163 Image (sha 95c7afb1...) is packed for a phone test and kept elsewhere; the
Image now in /mnt/ssd/r13-sol-out (5d884824 = b2a4b08ea) may be overwritten.

## Review R7 on b2a4b08ea: CHANGES
b2a4b08ea replaced the deferred-close machinery with "open/close wait while system sleep holds the
radio". R6-1, R6-2, R6-4, R6-5, R3-5 are now CLOSED; keep them closed. New findings:

1. BLOCKER · NORMAL — A Wi-Fi interface close can deadlock system suspend. With default async PM,
   the parentless wiphy can run wiphy_suspend() concurrently with the DHD PCI suspend callback. If
   DHD takes the reservation first, a queued cfg80211 worker closing an up, socket-owned virtual
   interface takes RTNL and then waits in DHD's ndo_stop. wiphy_suspend waits for RTNL, and
   dpm_suspend() waits for that callback before it can reach the resume that releases the
   reservation. The worker runs on the standard workqueue and can run after userspace freezes.
   (nl80211.c:4509,20301, net/wireless/core.c:345,365,545, net/wireless/sysfs.c:101,
   dhd_linux.c:7115,7804, dhd_pcie_linux.c:665,838,944, drivers/base/power/main.c:1858,1877)
2. SHOULD · NORMAL — The close wait starts after cfg80211 and netdev teardown have begun: a kernel
   close sends NETDEV_GOING_DOWN, cfg80211 leaves the connection / stops the AP and the netdev is
   deactivated before ndo_stop waits; if wiphy suspend already finished, system resume can restart
   DHD host-ready, queues, IRQs and the watchdog before the waiting close finishes. Same ordering for
   the post-D3-ACK unwind. (net/core/dev.c:1612,1625,1638, net/wireless/core.c:1364,1372,1554,
   dhd_linux.c:6541,7115, dhd_pcie.c:7193,7336,7368)
3. BLOCKER · FAULT — A failed endpoint restore can leave bus mastering enabled into ring teardown:
   DHD saves PCI_COMMAND with bus mastering on and drops its enable reference; PCI core restores
   PCI_COMMAND in resume-noirq; if a later BAR1-window write/readback fails with the link up, DHD
   returns before reacquiring the enable reference; HANG leaves PCI_COMMAND alone; the next close
   sees a zero enable count, skips disabling the device, and resets the protocol rings before the RC
   is powered off. (dhd_pcie_linux.c:1156,1188,1298,1314,1522,2614, drivers/pci/pci-driver.c:585,988,
   drivers/pci/pci.c:1921, dhd_pcie.c:5705,5724,5730). Also applies to the R2-7 rollback path.
4. SHOULD · FAULT — Failed RC retrain leaves g_wifi_on, dhd->up and IFF_UP set; recovery depends on
   the HAL acting on the HANG notification (pcie-exynos9810.c:1277,1640, dhd_pcie_linux.c:1522,1560,
   dhd_linux.c:6322,6359,6482,16182, wl_android.c:4968).

## Direction from me (project lead)
- Analysis for 1/2: the reservation is our own artifact. Only radio power transitions (Wi-Fi on/off,
  i.e. the primary interface's open/stop that call the wifi on/off / devreset path) can conflict with
  the system-sleep handoff. Closing or opening a secondary/virtual interface (p2p, socket-owned vifs,
  AP vifs that do not change radio power) must NOT wait on the reservation at all.
  First enumerate (and list in the report) which DHD ndo_open/ndo_stop paths actually change radio
  power or touch the bus, and which kernel callers can reach them after userspace is frozen.
- Make only the radio-power paths wait, and make that wait deadlock-proof: bounded (a short timeout,
  e.g. 2-5 s), and on timeout fall back to the c4ef89163 behaviour for that one case (record the off,
  return; system resume then performs the off before any datapath restart — or simply return -EBUSY
  for an open). Never hold the wait across anything a PM callback can need (RTNL is the known one;
  if the radio-power path holds RTNL, the bounded wait is what breaks the cycle — say so explicitly).
- For 2: move the radio-power wait (or the reservation check) to before cfg80211/netdev teardown if a
  hook exists (e.g. a NETDEV_GOING_DOWN notifier or the wl_cfg80211 down path), or show that the
  remaining window cannot restart the datapath. Prefer the smallest correct change.
- For 3: on any endpoint restore/rollback failure after PCI core restored PCI_COMMAND, explicitly clear
  bus mastering (and memory decode if appropriate) on the endpoint before returning, so the later
  close cannot reset rings with DMA enabled.
- For 4: check what 4.9's DHD does after a resume link failure (read-only /root/crownlte-hid-kernel,
  bcmdhd tree). If 4.9 also leaves Wi-Fi logically on and relies on the HANG -> HAL restart, keep the
  current behaviour and say so (parity with the daily OS is acceptable). Otherwise do the minimum.
- Keep the change small; no new machinery beyond what this needs.

All other R2-R7 findings are CLOSED; keep them closed.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD b2a4b08ea.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff b2a4b08ea --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
