# Brief: pack the next sleep test, int16-sleepu-r21 (pack + verify; no phone, no kernel build)

## What r21 is
- Kernel: branch madera-a at f2e75fd6a in /mnt/ssd/r13-sol (= r20's uart-a 26c8e3a8f + the codec reset pin
  sleep state (gpg1-0 CON_PDN=3, PUD_PDN=0 via a PERIC0 pinctrl hog) and a read-only codec IRQ line per
  deep resume; sleep-1.md section 22; Sol madera-a R1-R2, R2 APPROVE). Built in /mnt/ssd/r13-sol-out:
  Image sha256 06444c17443f0b508d3fd9cb33630eae4c8b351038dd01234d4afdfdc3f4cbd1 (33808392 bytes expected),
  sleepu DTB /mnt/ssd/r13-sol-out/exynos9810-crownlte-romram-v23a-int16-sleepu.dtb sha256
  50c142a083979e4223b3e1731285371f8b89f25c3b04db577a8333502635f6f5. Do not rebuild; verify the hashes.
  Prove the DTB: build-dtb.sh (/mnt/ssd/int14-tools/romram-src/build-dtb.sh) of madera-a's sleepu DTS
  reproduces it byte for byte.
- ko dir /mnt/ssd/int16-tools/ko-sleepu-r21: Image, vmlinux, System.map, .config and the sleepu DTB from
  /mnt/ssd/r13-sol-out, SHA256SUMS, short PROVENANCE (branch, HEAD, clean worktree, all hashes). Symbols
  stay with the Image.
- THE DTB CHANGES this time (r20: 24471cfc...). Show the structural DTB diff vs r20 (dtc -s decompiled,
  phandle renumbering normalised): only the gpg1-0 hog/group on pinctrl@10430000 may differ; anything else
  is a FAIL. Account for the DTB size change in the loader layout (as r15->r16 did for the Image).
- Everything else as r20: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r20 (gekko /mnt/ssd/int16-tools mkko-r20.sh, mk20.py, pack-su-r20.sh, verify-su-r20.py,
mkshim20.py, shim-repro-su-r20.py and their logs). Make the r21 versions; verify must PASS with the same
strict rules (every differing loader byte explained). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r21. Check the new Image contains the
r21 codec line strings (sleep-1.md 22.4) and that r20's UART, r19's pad/RC0 and r18's watch strings are
still there. Copy recovery.img + manifest.json to
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r21\ with SHA256SUMS and a PROVENANCE.txt modelled
on ..\int16-sleepu-r20\PROVENANCE.txt: current-pack header first; why r21 (r20 result,
int16-sleepu-r20-run-20261126-144748: UART fixed, deep woken at once, madera IRQ 109 nobody cared, WAKEUP_STAT
bit 31 on try 1); what changed (section 22); expected and must-not lines from 22.5 plus r20's that still
hold; open items (22.6, incl. WAKEUP_STAT bit 31); what to pull afterwards (pstore first); run line: harness
18f as r20 with EXPECT_IMG_SHA256 = the new recovery.img sha256, EXPECT_CAP_SHA256 =
ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check), RETURN_SECS=600, 470 s. Run
ATTENDED. "Contains device data: do not publish".

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18-r20 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction and structural diff vs r20, verify result, shim-repro
result, PC dir contents.
