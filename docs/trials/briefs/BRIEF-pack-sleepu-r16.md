# Brief: pack the next sleep test, int16-sleepu-r16 (build + pack + verify; no phone)

## What r16 is
- Kernel: branch sleep-r14 at 94fea6bc2 (Wi-Fi round 13; reviewer R14 left only FAULT-reach
  findings, so per the project's stopping rule it goes to the phone). Image already built in
  /mnt/ssd/r13-sol-out (sha256 21537b4a872220c33b7bab0aa9c071af9365a3bc1012fc419847cd0a7637d874);
  rebuild only if the worktree state differs, and confirm the hash.
- Trial DTB: the r15 sleepu DTB with ONE change: `samsung,trial-sleep-plan = <0 15 1 15>;` (was
  `<0 45 1 120>`, arch/arm64/boot/dts/exynos/exynos9810-crownlte-trial-sleepu.dtsi:26). Reason: the
  4.9/Lineage health HAL keeps a 60 s CLOCK_BOOTTIME_ALARM timerfd while on the charger, which woke
  every r15 step early (confirmed on the phone, see
  C:\Users\Patrick\tools\trial-romram-20261104\rtc-alarm-sample-49-20261125.txt and the r15 run dir).
  15 s steps fit inside that window. No kernel code change for this.
  Make it a commit on a NEW branch `sleepu-r16` created from 94fea6bc2 in /mnt/ssd/r13-sol (git switch -c
  sleepu-r16 94fea6bc2; worktree is clean), commit message explaining the above, trailer
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`, author dotcomdomain
  <317692994+dotcomdomain@users.noreply.github.com>, `git commit -F`. Do not push. Build the DTB in
  /mnt/ssd/r13-sol-out. Diff the new DTB against the r15 DTB (09d59e45, in
  /mnt/ssd/int16-tools/ko-sleepu-r13/arch/arm64/boot/dts/exynos/) structurally (dtc -I dtb -O dts
  both, diff): the ONLY difference must be that property.
- Everything else as r15: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Follow the r15 method exactly: gekko /mnt/ssd/int16-tools/mk15.py generated pack-su-r15.sh and
verify-su-r15.py (read them and pack-su-r15.log). Make mk16.py / pack-su-r16.sh / verify-su-r16.py
the same way, with the r16 Image and DTB (both by hash), ko dir ko-sleepu-r16, output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r16. Verify must PASS
(Image, DTB, ramdisk at the expected loader offsets; outside the blobs only the build date may differ
from r15's loader). Then copy recovery.img + manifest.json to the PC as
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r16\ with SHA256SUMS and a PROVENANCE.txt
modelled on ..\int16-sleepu-r15\PROVENANCE.txt: what changed (Wi-Fi rounds 8-13 summary from
`git log 3f6c1d9eb..94fea6bc2`, the plan change and why), expectations (all r15 expectations; plan
steps `want s2idle 15 s` and `want deep 15 s`; each step should now be woken by its own alarm:
`fired 1`, PASS for s2idle; deep may PASS or give a clear reason; the r15 "must NOT appear" lines
still must not appear, plus any new round 8-13 warning lines that indicate a fault path, list them
from the code), "Contains device data: do not publish", and the run line: harness 18f command as
r15 with EXPECT_IMG_SHA256 = the new recovery.img sha256. Remove the "OWNER PRESENT ONLY" line and
instead write: "Owner authorized unattended runs 2026-11-25 (a hang stays dark until the owner is up)".

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. /mnt/ssd has ~1.5 GB free: keep new
dirs small (one ko dir with Image+DTB, one pack dir). `make -j2`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never
`git worktree remove`; rm -rf only literal paths you created. Do not touch /mnt/ssd/r13-opus,
/mnt/ssd/pa-sol or their out dirs. No phone access; never type `adb`. Never print device data;
hashes only.

## Report (under 20 lines)
Commit, Image/DTB/recovery.img sha256, DTB diff result, verify result, PC dir contents.
