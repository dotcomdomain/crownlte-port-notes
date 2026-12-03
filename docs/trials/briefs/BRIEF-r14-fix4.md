# Brief: sleep r14 PCIe/Wi-Fi suspend fix, fix round 4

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
Worktree /mnt/ssd/r13-sol, branch sleep-r14, HEAD 8e29d7e4a (on f3f2aadb4, c7268c48b, 65c73c6f1; base
80f45b2f3 = approved UFS sleep fix, not in scope). Build dir /mnt/ssd/r13-sol-out (same .config;
`make O=/mnt/ssd/r13-sol-out -j2 Image`). Context of the whole series: DHD (Broadcom Wi-Fi) powered
the Exynos PCIe RC off during system suspend, then pci_pm_suspend_noirq read root-port config and
took a synchronous external abort. The series keeps root config accessible, moves RC shutdown to the
Exynos parent's system noirq, and hands power cycles between DHD and the RC driver.

## Review R4 on 8e29d7e4a: CHANGES. Fix all of these.
1. BLOCKER — DHD can restart traffic with endpoint memory decoding or bus mastering disabled.
   dhd_pcie_linux.c:1229-1277 verifies D0, BARs and the BAR1 window, then calls pci_enable_device()
   and pci_set_master(). If the endpoint's PCI_COMMAND restore or enable writes do not stick, neither
   helper catches it (drivers/pci/setup-res.c:492-529, drivers/pci/pci.c:4334-4348); DHD proceeds to
   host-ready MMIO, queues, IRQ and watchdog restart (dhd_pcie.c:7330-7368). The same helper can
   report a successful rollback after a refused D3hot. Read back PCI_COMMAND (MEMORY and MASTER) after
   enabling and route a mismatch to the existing failure path, in both resume and rollback.
2. SHOULD — The reservation rejects Wi-Fi off after netdev teardown has already started. dhd_stop()
   tears down cfg80211 and clears `up` before calling the guarded off helper; on -EBUSY dhd_stop()
   discards it and returns success (dhd_linux.c:6337-6350,6465-6523, wl_android.c:4839-4847,
   5000-5005). System resume can then restore a radio whose netdev was closed. The open path instead
   fails and forces a reset on the next attempt (dhd_linux.c:6741-6761). Make the off path either
   wait for the reservation to clear (it is bounded by the suspend/resume transition) or record that
   the radio must be powered off at resume / reset on next open, so a closed netdev never comes back
   with the radio running. Do not let a radio transition repeatedly veto suspend.
3. SHOULD — A one-time boot snapshot failure still leaves Wi-Fi unavailable: if
   pci_store_saved_state() returns NULL after enumeration, ex_poweron_locked() powers off the RC and
   returns -ENOMEM (pcie-exynos9810.c:1087-1094,1149-1158,1180-1184); WLAN platform probe drops REG_ON
   and records the error; built-in DHD init skips driver registration, so no wlan0 exists to trigger
   the runtime retry (dhd_custom_exynos.c:235-255, dhd_linux.c:13552-13569). Make the boot path
   recover (e.g. retry the capture once, or keep the RC/driver registered and retry at first power-on).
4. SHOULD — The snapshot retry can cache a failed bridge-window rebuild: ex_save_root() calls the void
   pci_setup_bridge() and saves the result, while window writes and pci_save_state() header reads
   discard config errors (pcie-exynos9810.c:1074-1093, drivers/pci/setup-bus.c:674-703,
   drivers/pci/pci.c:1859-1868). A dropped MEM-window write can leave a reset window in the snapshot;
   later restore verifies against the same bad value (pcie-exynos9810.c:498-507,1105-1111,1155-1168).
   Verify the rebuilt windows against the enumerated resources (not against themselves) before saving.
5. SHOULD — DHD rebind fails after unbind with Wi-Fi already off: accelerated off powers the RC down,
   removal leaves it down, the parent keeps it down across sleep (dhd_pcie_linux.c:1501-1504,
   1651-1691, pcie-exynos9810.c:1518-1545). Rebind goes straight to endpoint setup without bringing up
   the RC; the config gate rejects the vendor read and dhdpcie_dongle_attach() fails
   (dhd_pcie_linux.c:2100-2109, pcie-exynos9810.c:446-458, dhd_pcie.c:1649-1654). Power the RC up
   before endpoint setup on (re)bind, or restore it at removal.
6. NIT — Unbind can leak the endpoint suspend snapshot: accelerated off allocates pch->state, detach
   frees pch after handling only default_state (dhd_pcie_linux.c:1120-1124,1235-1240,1636-1646).
7. NOTE (reviewer) — the series removes the base driver's unconditional PHY isolation register update
   on the parent resume path (pcie-exynos9810.c:1532-1551), so an idle controller may no longer get
   the same PHY isolation state as before. Restore that update for an RC that stays off, or show from
   the base driver and 4.9 that it is unnecessary; say which in the report.

Closed in R4, keep them closed: R3-2, R3-3, R3-4, R3-6, R2-1, R2-2, R2-4, R2-6, R2-8. Keep the change
small and local; no refactoring beyond these fixes.

## Verification
- `make -j2 Image` passes; W=1 on every touched C file: no new warnings.
- Run the existing host models (UFS query guard, read-only guard, fail-stop model) as the last round
  did; they must still pass.
- `git diff 80f45b2f3 --stat` and `git diff 8e29d7e4a --stat`.

## Commit
One new commit on top (or a small number, one per logical fix). Commit with
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`.
Do not push. Re-read generated command lines before running them.

## Report (under 70 lines)
Commits with subjects, both diff stats, Image sha256, per-finding what you changed (file:line), test
results, and what the next phone run must show for each fix.
