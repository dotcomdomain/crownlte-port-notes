# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 10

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD c8254b1a3 (on d7aea8cc3, 3f6c1d9eb, b2a4b08ea, c3fa87e76, c4ef89163, 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the 3f6c1d9eb Image (sha 280d9039...) is packed for an attended phone test (int16-sleepu-r15)
and kept elsewhere; the Image in /mnt/ssd/r13-sol-out may be overwritten.

## Review R10 on c8254b1a3: CHANGES
CLOSED now: R9-1 (deferred worker), R9-3a/3b, R9-5; everything closed earlier stays closed.
R8-6/R7-4 OPEN by decision (4.9 parity). Findings:

1. BLOCKER · FAULT — Wi-Fi can reopen during PCI unbind. The early close drops RTNL while the netdev
   is still registered; dhd_open() ignores radio_close_detaching, so an open can run after remove
   checked MASTER or powered the RC down and re-enable DMA; remove then tears down the bus and
   dhd_detach() can dev_close() again after INTx and bus locks are gone. (dhd_linux.c:6617, :7083,
   :13209, dhd_pcie_linux.c:1881, :2895, dhd_pcie.c:2250)
2. BLOCKER · FAULT — The early forced close can reset DMA rings before MASTER is verified: with wlan0
   up and a forced REG_ON cycle pending, unbind enters dev_close() before remove's MASTER check; if
   the MASTER clear write fails and master_unsafe was unset, pci_disable_device() does no readback and
   DHD resets the rings before cutting the link. (dhd_pcie_linux.c:1881, :2813, dhd_linux.c:6477,
   dhd_pcie.c:5705, :5724, drivers/pci/pci.c:2274)
3. SHOULD · NORMAL — The stale-vif cleanup added in round 9 can disrupt the STA connection: the next
   create issues a firmware delete without waiting for IF_DEL; if that event arrives while the old
   name is absent, dhd_ifname2idx() falls back to index 0 and the handler deletes wlan0's flow rings;
   if it arrives while the next IF_ADD is pending, wl_cfg80211_notify_ifdel() can complete the create
   with the delete's indices. (wl_cfg80211.c:2368, :2810, :3855, :3889, dhd_common.c:4372,
   dhd_linux.c:2274)
4. SHOULD · NORMAL — The stale record is single-slot and lost on refused MAC query/delete; a retained
   dynamic STA/AP vif blocks same-name recreation, and the generic create failure can reach the
   IF_ADD HANG path; index+MAC reuse can match a later interface. (wl_cfg80211.c:2359, :2376, :2510,
   :2545, :3833, :4022)
5. SHOULD · FAULT — devreset IOVAR checks ownership without claiming the radio gate; suspend can
   reserve between that check and the reset. (dhd_common.c:3054, :3090, dhd_pcie.c:6203, :6522,
   dhd_pcie_linux.c:958, :976)
6. SHOULD · FAULT — A failed REG_ON low write is logged but the owed close still completes in software
   (helper clears g_wifi_on and returns the error; the stop path discards it; accelerated open can
   proceed after an unverified cycle). (wl_android.c:4811, :4845, :4975, dhd_linux.c:6479, :6532)

## Direction from me (project lead)
Round 10. Rounds keep adding machinery that creates new findings. This round must make the code
SMALLER where it can.
- 3 and 4: REMOVE the round-9 stale-vif bookkeeping entirely (the kept bssidx/MAC record and the
  delete-before-create). Keep only: an IF_DEL that fails because system sleep held the bus does not
  set iface_op_failed / memdump / HANG at that moment, and sets the force flag so the next Wi-Fi off
  cycles REG_ON. Policy for the leftover firmware vif: if a later create of an interface collides and
  fails, let the EXISTING vendor failure path run (IF_ADD failure -> HANG -> the Android HAL restarts
  Wi-Fi, which clears firmware state). That is the 4.9 recovery model and self-heals; the case needs
  a vif removed by a kernel worker inside the few-ms reservation window, so it is very rare. Check in
  the 4.9 tree (/root/crownlte-hid-kernel bcmdhd) what 4.9 does when IF_DEL fails with the bus
  suspended, and state it in the commit message.
- 1: dhd_open (and any other netdev open path into DHD) must refuse (-ENODEV or -EBUSY) once
  radio_close_detaching is set, checked under the same lock remove sets it. dhd_detach's later
  dev_close must be a no-op if the early close already ran.
- 2: put the MASTER readback + RC-off fallback into the common device-disable path used by every
  close (not only remove and failed resume), so no ring reset can happen with MASTER unverified. If
  that is already one function, call it from the early close too. Prefer one place.
- 5: devreset must claim the radio gate (the same begin/end used by radio power transitions) for the
  duration of the reset, not just check it.
- 6: if the REG_ON low write fails, do not report a clean off: keep the force flag set and make the
  next open do a full power cycle that verifies REG_ON (or fail the open with an error and log).
  Smallest change.
Do not touch the parent PCIe driver unless a fix requires it. Report the net line change of this
round (it should be negative or near zero).

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD c8254b1a3.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff c8254b1a3 --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
