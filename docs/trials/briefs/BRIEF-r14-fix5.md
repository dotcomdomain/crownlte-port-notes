# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 5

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD c4ef89163 (on 8e29d7e4a, f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

Earlier rounds were written by another coder; the current code is the starting point. Read
`git log 80f45b2f3..HEAD` messages and the code before changing anything.
NOTE: the Image currently in /mnt/ssd/r13-sol-out (sha 95c7afb1...) has already been packed for a
phone test (copy kept elsewhere), so rebuilding there is fine.

## Review R5 on c4ef89163: CHANGES. All four findings need a hardware fault or unusual action
(REACH: FAULT); none is reachable in ordinary use. Fix all four, minimally.
1. BLOCKER — DHD can restart traffic with upstream DMA blocked. If the root port's
   PCI_COMMAND_MASTER stays clear after retraining and restore, the root check passes as long as bus
   numbers, MEM window and memory-decode match (pcie-exynos9810.c:498). PCI core can skip rewriting the
   bridge command because its cached is_busmaster is true (drivers/pci/pci.c:2152). The endpoint passes
   its own command check, and DHD sends host-ready and restarts queues/IRQs/watchdog
   (dhd_pcie.c:7336). Check the root port's MASTER bit too (both system and runtime restore) and treat a
   mismatch as a restore failure.
2. BLOCKER — Failed rebind leaves a dangling link-down callback. Rebind powers up the RC and registers
   the event embedded in `bus` (dhd_pcie_linux.c:2235). If IRQ registration or netdev attachment
   fails, probe cleanup frees `bus` without deregistering that event (dhd_pcie_linux.c:2310,
   dhd_pcie.c:2297); link-down work can dereference the freed event (pcie-exynos9810.c:909).
   Deregister (and flush pending link-down work) on every probe failure path after registration.
3. SHOULD — A deferred close still restarts the datapath before shutdown. A kernel close during the
   reservation tears down cfg80211 and NAPI, records the pending off, returns success; ordinary PCI
   resume then sends host-ready and restarts queues/IRQs/watchdog before consuming the pending off;
   suspend unwind after a successful endpoint suspend follows the same order
   (dhd_crownlte_selftest.c:242, dhd_linux.c:6416, dhd_pcie_linux.c:910,667). Consume the pending off
   before any datapath restart on both paths.
4. SHOULD — A failed RC retrain leaves Wi-Fi marked on until userspace recovers: failed parent resume
   powers the RC down; DHD marks link-down and requests a hang notification while the radio flag and
   primary netdev stay up (pcie-exynos9810.c:1267, dhd_pcie_linux.c:1502, dhd_linux.c:16146,
   wl_android.c:4973). Make the kernel state consistent (e.g. mark the radio off / carrier off so the
   HANG -> Wi-Fi HAL restart path re-initializes cleanly). Keep it to the minimum; explain what Android
   will see.

All other R2-R4 findings are CLOSED; keep them closed. Keep the change small and local.

## Verification
- `make -C /mnt/ssd/r13-sol O=/mnt/ssd/r13-sol-out ARCH=arm64 LLVM=-18 -j2 Image` passes (the command the last round used); W=1 on every touched C file: no new warnings versus HEAD c4ef89163.
- The UFS guard host models (under /mnt/ssd/ufsq-tools and Documentation/crownlte) cover UFS code this round
  does not touch; skip them unless you change UFS code. Report the Image sha256.
- `git diff 80f45b2f3 --stat` and `git diff c4ef89163 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
