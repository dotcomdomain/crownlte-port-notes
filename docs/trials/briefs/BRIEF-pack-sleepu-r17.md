# Brief: pack the next sleep test, int16-sleepu-r17 (pack + verify; no phone, no kernel build)

## What r17 is
- Kernel: branch deep-b at f3eb3d09c in /mnt/ssd/pa-sol (= r16 base 64e45fa5b: Wi-Fi round 13 + 15 s
  trial plan, plus the deep-refusal fix 3a965a160, follow-up 6e2afbae9 and fix round 2 f3eb3d09c).
  Image already built: /mnt/ssd/pa-sol-out/arch/arm64/boot/Image, sha256
  840cebbfa16174bea59fb69d980ed66c9941a7938caa98da5858a26d078c93ad (confirm; do not rebuild).
  Copy it into a new ko dir together with the vmlinux and System.map from pa-sol-out (keep the
  symbols next to the Image).
- DTB: exactly the r16 DTB (b54d20feee81a1f61923dcb522e76740d21cefce84fe85f5fa04bc4b2f5a65cd, gekko
  /mnt/ssd/int16-tools/ko-sleepu-r16/...): deep-b does not change the DT. Verify by hash.
- Everything else as r16: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r16: gekko /mnt/ssd/int16-tools/mk16.py, pack-su-r16.sh, verify-su-r16.py,
shim-repro-su-r16.py (read them and their logs). Make the r17 versions (ko dir ko-sleepu-r17, output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r17). verify must PASS with the
same strict rules (every differing loader byte explained). Copy recovery.img + manifest.json to
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r17\ with SHA256SUMS and PROVENANCE.txt
modelled on ..\int16-sleepu-r16\PROVENANCE.txt: what changed vs r16 (deep-b summary: INFORM hint 4,
SYS_SLEEP armed inside .enter after all gates, cancel = CPU0 disarm only, stale CPU0 GRP2 pending
cleared, disarm verified with fault + deep-idle-off last resort, thaw fault outcome, suspend core
records why .enter was skipped, IRQ-off lines buffered and flushed later, per-CPU thaw and psci
CPU_ON call/returned lines), the expected new log lines for the deep step (read
Documentation/crownlte/sleep-1.md sections 17-18 in the deep-b tree: exact formats), what a pass
looks like (step 2: no `deep refused: cal_pm_enter`, a `deep: CPU_SUSPEND`, `thaw: ... done, 8 of 8
CPUs online`, a deep cycle outcome; deep verdict expected INCONCLUSIVE watchdog-not-tested at 15 s),
what a recurrence of the r16 hang would look like and which line pinpoints it, the r15/r16
must-not lines, "Contains device data: do not publish", the unattended-authorization line, and the
harness 18f run line with EXPECT_IMG_SHA256 = the new recovery.img sha256.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. /mnt/ssd ~1.3 GB free: keep new dirs
small. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any QEMU VM; no recursive greps over
all of /mnt/ssd; never `git worktree remove`; rm -rf only literal paths you created. No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, verify result, PC dir contents, the key expected lines.
