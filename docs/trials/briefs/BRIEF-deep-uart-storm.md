# Brief: deep-resume interrupt storm on the BT UART (r18 finding) — diagnose and fix

## Context
Exynos 9810 (crownlte) Linux 6.12 port, the owner's phone. Branch resume-a 214d6419d (= r18 kernel).
Docs: Documentation/crownlte/sleep-1.md (sections 17-19 cover deep sleep, the r17 stall and the trial
sleep watch). r18 run evidence (read-only, PC):
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r18-run-20261126-092728\ (pstore files:
dmesg-ramoops-0 is raw deflate, zlib.decompressobj(-15); pmsg-ramoops-0; run-sheet-evidence.txt;
serial capture). The evidence holds device data: quote only kernel log lines you need, never MAC
addresses, serial-number-like IDs, IMEI or phone numbers.

## What r18 showed (step 2 = first deep SYS_SLEEP cycle, after a passing s2idle step)
- Deep entry and CPU thaw worked (`thaw: done, 8 of 8 CPUs online`), then resume_noirq, resume_early,
  resume started; no PM progress for 27.8 s; soft lockup on CPU0 -> panic -> the trial watch's report
  -> checked SWRESET -> Lineage (the r18 recovery route worked).
- Panic CPU0 line: `cpu0 swapper/0:0 at arch_local_irq_enable+0x4/0x8; HPPIR 5 RPR 0xa0; SGI/PPI pend
  0x20 act 0x8000000; IRQs: 80(hw 454 10840000.serial)+10456478 88(hw 432 spi-s3c64xx)+199992
  109(hw 2 madera IRQ)+99996` (counts since dpm_prepare, ~28 s).
- `GIC SPIs pending+enabled: 1: 454(irq 80 10840000.serial)->0x1`; `GIC SPIs active: 0`.
- 10840000.serial = BT UART (serial_bt, ttySAC1, exynos9810-crownlte-romram-bt.dtsi /
  -clocks.dtsi). ~370k interrupts/s on CPU0 = livelock (r17's unexplained GIC loop).
- Also in the same cycle: `irq 109: nobody cared` + `Disabling IRQ #109` (madera codec IRQ, a GPIO/EINT
  line) at 226 s; spi-s3c64xx at ~7k/s; PCIe RC0 link never came up after deep (10 tries, `poweron
  failed: -32`, `resume_noirq exynos9810-pcie 116a0000.pcie: 440419 us FAILED`) while it came up
  normally after s2idle; an `i2c i2c-1: Transfer while suspended` warning (muic_poll) at 203.80 s.
- Missing from the report: no `in flight:` line anywhere (expected on the soft lockup route per the
  r18 PROVENANCE, int16-sleepu-r18\PROVENANCE.txt).

## Task
1. Root cause, with evidence from the code and the logs (not guesses): why does the BT UART interrupt
   re-pend endlessly after deep SYS_SLEEP but not after s2idle? Candidates to confirm or rule out:
   pad retention / pinctrl state of the PERIC pins not restored or released after SYS_SLEEP (RX line
   low -> endless break/error interrupts; would also explain madera EINT and PCIe pins), USI/UART
   register or clock state lost in deep and the IRQ unmasked before the UART driver's resume restores
   it, the ISR unable to clear the status (clock gated), the BT chip powered off driving RX low. Say
   which common cause (if any) covers the UART storm, madera IRQ 109 and the PCIe RC0 failure; if they
   are separate, say so and rank them.
2. Fix the cause in the daily code paths (not trial-only), so a deep cycle resumes with no storm. A
   defensive measure alone (e.g. masking the UART IRQ) is not enough if the cause is upstream of it;
   if you add one, it must not hide a real fault. If the PCIe failure has the same cause, fix it in
   the same change; if not, document it in sleep-1.md as the next item with your evidence.
3. The missing `in flight:` line on the soft lockup route: find why and fix it (trial watch).
4. Host/unit tests where the code allows; W=1 on the changed objects; build the Image (and the sleepu
   DTB if the DT changes, with /mnt/ssd/int14-tools/romram-src/build-dtb.sh). Update sleep-1.md
   (new section 20) with the diagnosis, the fix and what the next run (r19) must show.

## Rules
- gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. /mnt/ssd has ~0.5 GB free: no new
  out dirs, no copies of trees; incremental builds only in your assigned out dir.
- NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd
  (grep inside your worktree is fine); never `git worktree remove`; rm -rf only on literal paths you
  created. No phone access. Never write PMIC, charger, firmware or NVM settings from new code paths
  beyond what the existing driver already does.
- Commit with `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
  message ending with a blank line and the trailer for your arm (below). No push.

## Report (under 25 lines)
Root cause with the deciding evidence (file:line, log lines), fix commits, tests, W=1, Image (and DTB)
sha256, what r19 must show, open items.
