# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 11

You are the coder for this round. Continue the existing branch; do not start over.

## Hosts and rules
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  4 shared cores: `make -j2`, each build in the foreground, at most 10 min per call (repeat if needed;
  never background a build and end your turn).
- Work only under /mnt/ssd. It has ~1.8 GB free: create nothing big, no extra build dirs. Keep /dev/shm use tiny.
  NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM. No recursive greps over all
  of /mnt/ssd. Never run `git worktree remove`. `rm -rf` only literal paths you created.
- Reference (read-only): 4.9 vendor kernel of the phone's daily OS, /root/crownlte-hid-kernel.

## Where
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD 596e5aff6 (on c8254b1a3, d7aea8cc3, 3f6c1d9eb, b2a4b08ea, c3fa87e76, c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the 3f6c1d9eb Image (sha 280d9039...) is packed for an attended phone test (int16-sleepu-r15)
and kept elsewhere; the Image in /mnt/ssd/r13-sol-out may be overwritten.

## Review R11 on 596e5aff6: CHANGES
CLOSED now: R10-1, R10-3, R9-1/5, R9-3a/3b, R9-4; earlier closures stand. R8-6 OPEN by decision.

1. BLOCKER · NORMAL — Wi-Fi can stay off after the HAL restarts it (a recovery loop introduced by
   round 10). A sleep-blocked IF_DEL leaves a firmware vif; a later IF_ADD collision sets
   iface_op_failed and sends HANG. During the HAL restart, the forced off can shut the RC down and
   drive REG_ON low, yet dhd_net_bus_devreset() returns BCME_ERROR for the old interface error
   before clearing it, leaving g_wifi_accel_on set. On the next open the forced-off retry reads PCI
   config with the RC already off; the MASTER fallback sets is_linkdown, so devreset fails again even
   when REG_ON low succeeds. Each later open exits before the power-on code that clears is_linkdown.
   The same loop prevents recovery after a failed retrain (the R8-6 path). (wl_cfg80211.c:2497-2513,
   2691-2696, dhd_linux.c:14738-14764, dhd_common.c:482-486, 514-518, dhd_pcie.c:5783-5848,
   dhd_pcie_linux.c:2812-2816, wl_android.c:4786-4806, 4830-4834, 4954-4972)
2. SHOULD · FAULT — the pcie_suspend set ioctl publishes DHD_BUS_BUSY_IN_DHD_IOVAR before claiming
   the gate; PM that just reserved the bus waits for that bit while the ioctl waits for PM; the ~100
   ms PM timeout breaks it with -EBUSY (suspend aborted). (dhd_common.c:3016, 3054, 3090-3098,
   3141-3162, dhd_pcie.c:4999-5007, dhd_pcie_linux.c:953-955, 971-999, 1026-1031)
3. BLOCKER · FAULT — remove's MASTER fallback can cut the RC while hotspot traffic still uses the BARs:
   with swlan0 active, closing wlan0 skips radio shutdown; remove closes only wlan0 then may power the
   RC down before publishing is_linkdown; hotspot TX or a scheduled DPC can reach MMIO in between.
   (dhd_linux.c:6335-6341, 6617-6625, dhd_pcie_linux.c:1874-1878, 1900-1915, 2812-2816,
   dhd_pcie.c:2134-2142, 5731-5754, 9561-9599, 9699-9730, pcie-exynos9810.c:1011-1033)
4. SHOULD · FAULT — debug unbind after an accelerated off leaves the global g_wifi_accel_on set; rebind
   enumerates, netdev registration calls the forced-off helper which leaves it set, and the first open
   enters the finding-1 loop. (dhd_linux.c:6617-6625, 13007-13010, 13138-13144,
   dhd_pcie_linux.c:2286-2302, 2496-2501, 2812-2816, wl_android.c:4770, 4786-4806, 4830-4834,
   4989-5001)

## Direction from me (project lead)
Round 11. The loop in 1 came from round 10's retry logic interacting with old sticky error state.
Fix it by making the state machine simple and convergent, not by adding another special case:
- "Off" must be idempotent and must END in a clean state: if the RC is already off / link down, a
  forced off is a success (do not read config space of a powered-off RC; check the RC power state
  first). A successful off (REG_ON low confirmed) clears every sticky bus/iface error it is meant to
  recover from (iface_op_failed, is_linkdown, the force flag, g_wifi_accel_on as appropriate),
  regardless of the order errors were recorded in. Only a failed REG_ON low write is a failed off.
- "On" must start from that clean state and must be able to clear is_linkdown itself.
- 4: per-instance state where possible; at minimum probe/rebind must reset g_wifi_accel_on (and any
  other global radio state) to match the real power state it just established.
- 3: remove must stop every DHD datapath user before any RC power cut: close swlan0 (and any other
  DHD netdev) as well as wlan0 before the MASTER check, and publish is_linkdown / stop DPC and TX
  before the fallback powers the RC off.
- 2: claim the gate before publishing DHD_BUS_BUSY_IN_DHD_IOVAR for these IOVARs, or have the PM
  side not wait on a busy bit owned by a task blocked on the gate. Smallest change.
- REQUIRED TEST (new): write a small host-side model of the radio on/off state machine (C or Python,
  committed under Documentation/crownlte/ or tools/testing/crownlte/) covering g_wifi_accel_on,
  is_linkdown, iface_op_failed, the force flag, RC power state and REG_ON, with the operations: open,
  close, forced off, HANG -> HAL restart (off then on), failed retrain, IF_DEL failure during sleep,
  IF_ADD collision, REG_ON write failure (transient), unbind/rebind. Enumerate all sequences up to a
  reasonable depth and check the liveness property: from any reachable state, once hardware writes
  succeed again, one HAL restart (off then on) brings Wi-Fi up. Also check: no config read while
  the RC is off. Mirror the real code's decisions faithfully (cite the functions). Include at least
  two mutants (e.g. re-introduce "off returns the old iface error", "on does not clear is_linkdown")
  that the model must catch. Report counts.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD 596e5aff6.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff 596e5aff6 --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
