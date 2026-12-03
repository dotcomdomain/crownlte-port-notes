# Brief: pack the next sleep test, int16-sleepu-r22 (pack + verify; no phone, no kernel build)

## What r22 is
- Kernel: branch wake31-a at HEAD (3f048e8df unless told otherwise; Image built from c4b0d84e8, 3f048e8df is doc-only; check `git log -1` and a clean
  worktree) in /mnt/ssd/r13-sol (= r21's madera-a f2e75fd6a + the BT UART USI wrapper stopped and the UART
  UCON IRQ modes cleared for a deep (SYS_SLEEP) suspend on 9810 only, the WAKEUP_STAT2 decode and the
  pre-entry line; sleep-1.md section 23; Sol wake31-a R1-R3; console UART ports are left untouched). Built in /mnt/ssd/r13-sol-out:
  Image sha256 ef040b09438dcfc0516a69aa85e622b01f698caecf642e20274105b1545286c5 (33808392 bytes
  expected; if the size differs, account for it in the loader layout). sleepu DTB
  /mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb sha256
  83a66b3d6a30adf52a0997262692a369455989c6573f2fcb38e2f53bcc791687. Do not rebuild; verify the hashes;
  the Image in r13-sol-out must be the one built from wake31-a HEAD (check the build's version string /
  timestamps against the commit; if r13-sol-out holds a different build, STOP and report).
  Prove the DTB: build-dtb.sh (/mnt/ssd/int14-tools/romram-src/build-dtb.sh) of wake31-a's sleepu DTS
  reproduces it byte for byte.
- ko dir /mnt/ssd/int16-tools/ko-sleepu-r22: Image, vmlinux, System.map, .config and the sleepu DTB,
  SHA256SUMS, short PROVENANCE (branch, HEAD, clean worktree, all hashes). Symbols stay with the Image.
- THE DTB CHANGES (r21: 50c142a0...). Structural DTB diff vs r21 (dtc -s decompiled, phandle renumbering
  normalised): only the new samsung,wakeup-stat2-irqno property on the sleep node may differ; anything
  else is a FAIL. Account for any DTB size change in the loader layout.
- Everything else as r21: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r21 (gekko /mnt/ssd/int16-tools: the r21 versions of mkko, mk*.py, pack-su, verify-su,
mkshim, shim-repro and their logs). Make the r22 versions; verify must PASS with the same strict rules
(every differing loader byte explained). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r22. Check the new Image contains the
r22 strings (sleep-1.md 23.5: the pre-entry line, the STAT2 decode, the UCON-at-entry line) and that
r21's codec line, r20's UART, r19's pad/RC0 and r18's watch strings are still there. Copy recovery.img +
manifest.json to C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r22\ with SHA256SUMS and a
PROVENANCE.txt modelled on ..\int16-sleepu-r21\PROVENANCE.txt: current-pack header first; why r22 (r21
result, int16-sleepu-r21-run-20261126-203209: codec fixed, deep still 0 ms, WAKEUP_STAT=0x80000000/0x8
both tries); what changed (section 23); expected and must-not lines from 23.5 plus r21's that still hold;
open items (23.6); what to pull afterwards (pstore first); run line: harness 18f as r21 with
EXPECT_IMG_SHA256 = the new recovery.img sha256, EXPECT_CAP_SHA256 =
ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check), RETURN_SECS=600, 470 s.
"Contains device data: do not publish". Run mode: UNATTENDED under the standing idle rules (owner
2026-11-26); notify the owner only if a forced restart is needed.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18-r21 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction and structural diff vs r21, verify result, shim-repro
result, PC dir contents.
