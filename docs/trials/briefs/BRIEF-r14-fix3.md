# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 3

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD f3f2aadb4 (on c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

## Review R3 on f3f2aadb4: CHANGES. Fix all six.
1. BLOCKER — DHD can restart traffic after an incomplete PCI restore. dhd_pcie_linux.c:1139-1188
   checks endpoint presence and PCI helper return codes, but never verifies D0, the BARs, or the
   BAR1 window before dhd_pcie.c:7330-7368 sends host-ready and restarts queues, interrupts and the
   watchdog. The PCI core can log a refused D0 transition and return success, and pci_restore_state()
   has no error return (drivers/pci/pci.c:1490-1528,1973-1996). The system-resume path also skips the
   root-window verification used at runtime (pcie-exynos9810.c:1039-1046,1089-1099).
   Related R2-7 partial: a refused D3hot can return success and bypass rollback; a refused D0 can make
   rollback look successful (dhd_pcie_linux.c:1080-1095,1395-1409). Read back PMCSR/BARs/BAR1 window
   (and the root window on system resume) and route mismatches to the existing failure path.
2. BLOCKER — Deep resume can touch an uninitialized controller after DHD unbind. Unbinding with the
   RC up releases DHD without powering the host off (dhd_pcie_linux.c:1552-1592). The next suspend has
   no DHD request, so both platform noirq callbacks leave the RC marked EX_LINK_UP; root-port resume
   trusts that and accesses DBI (pcie-exynos9810.c:376-387,479-499,1445-1482). The base driver powered
   down and retrained any RC that was up. Every suspend with the RC up and no DHD owner must end in a
   state resume can handle (e.g. power it off in parent suspend_noirq, or power it off at unbind).
3. SHOULD — A radio transition can consume the system PM request. Accelerated Wi-Fi-on enters the same
   DHD resume code as system PM; a concurrent kernel caller between DHD posting the suspend request and
   platform noirq sees DHD_PCIE_SLEEP_SYSTEM, consumes the result while the link is up and clears the
   request; DHD can restart while system suspend continues (wl_android.c:4797-4799,
   dhd_pcie_linux.c:806-809,1410-1417, pcie-exynos9810.c:1171-1185,1453-1456). Exclude it (refuse or
   serialize radio transitions while a system-sleep request is outstanding).
4. SHOULD — The readiness loop can start a CFG0 read after its deadline: after the 20 ms sleep it reads
   before checking elapsed time, accepts a late valid vendor ID, and can extend an expired 1 s deadline
   on a late RRS (pcie-exynos9810.c:562,601-620,745-748). Check the deadline before each read; RRS can
   only extend while the first deadline has not passed.
5. SHOULD — A transient root-snapshot failure makes later Wi-Fi starts fail forever: host_registered is
   set before rp_saved is captured; if saving/allocating fails the RC powers off and later power-ons
   skip registration and fail -ENODATA (pcie-exynos9810.c:1005-1032,1085-1115). Retry the capture on
   the next power-on, or set the flag only after success.
6. SHOULD — The root PM domain is installed without the device lock: the child-bus hook changes the
   published root-port device's PM callbacks without the lock dev_pm_domain_set() requires
   (drivers/pci/probe.c:2710-2711,3031-3068,1188-1193, pcie-exynos9810.c:517-536,
   drivers/base/power/common.c:394-412). Take device_lock (or install it before device_add if possible).

Closed in R3, keep them closed: R2-1 (accelerated off), R2-4 (iATU), R2-6 (link-down generation),
R2-8 (churn). Keep the series as small as possible; do not refactor beyond these fixes.

## Verification
- `make -j2 Image` passes; W=1 on every touched C file: no new warnings.
- Run the existing host models (UFS query guard, read-only guard, fail-stop model) as the last round
  did; they must still pass.
- `git diff 80f45b2f3 --stat` and `git diff f3f2aadb4 --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
