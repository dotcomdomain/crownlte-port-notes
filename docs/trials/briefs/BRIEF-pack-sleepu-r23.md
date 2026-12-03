# Brief: pack the next sleep test, int16-sleepu-r23 (pack + verify; no phone, no kernel build)

## What r23 is
- Kernel: branch wakeclr-a at HEAD (1c6c5ccf5 unless told otherwise; Image from cd49f611b; check `git log -1` and a clean
  worktree) in /mnt/ssd/r13-sol (= r22's wake31-a 3f048e8df + the wake status clear at .prepare_late
  (deep only; the "deep: before the entry:" line is the read-back), and the deep USI stop writing 0x4 as 4.9 with a read-back line;
  sleep-1.md section 24; Sol wakeclr-a reviews). Built in /mnt/ssd/r13-sol-out:
  Image sha256 29f0bdde154c4ec513ca719e37b1265ca9e89b9d6d5aad2259705e8fa24a7f7e (33808392 bytes
  expected; if the size differs, account for it in the loader layout). Do not rebuild; verify the hash;
  the Image must be the one built from wakeclr-a's last code commit (version string / timestamps vs the
  commits, vmlinux objcopy reproduces it; later commits doc-only). If not, STOP and report.
- DTB UNCHANGED from r22: /mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb sha256
  83a66b3d6a30adf52a0997262692a369455989c6573f2fcb38e2f53bcc791687. Prove it: build-dtb.sh
  (/mnt/ssd/int14-tools/romram-src/build-dtb.sh) of wakeclr-a's sleepu DTS reproduces it byte for byte.
- ko dir /mnt/ssd/int16-tools/ko-sleepu-r23: Image, vmlinux, System.map, .config and the sleepu DTB,
  SHA256SUMS, short PROVENANCE (branch, HEAD, clean worktree, all hashes). Symbols stay with the Image.
- Everything else as r22: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r22 (gekko /mnt/ssd/int16-tools: mkko-r22.sh, mk22.py, mkverify22.py, mkshim22.py and
their outputs/logs). Make the r23 versions; verify must PASS with the same strict rules (every differing
loader byte explained; vs r22 only the Image may differ). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r23. Check the new Image contains the
r23 strings (sleep-1.md 24: the prepare_late clear line and the "USI deep stop: USI_OPTION" line)
and that r22's three lines, r21's codec line, r20's UART, r19's pad/RC0 and r18's watch strings are still
there. Copy recovery.img + manifest.json to
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r23\ with SHA256SUMS and a PROVENANCE.txt
modelled on ..\int16-sleepu-r22\PROVENANCE.txt: current-pack header first; why r23 (r22 result,
int16-sleepu-r22-run-20261126-220045: status 0x80000000/0x8 + EINT_PEND word 1 0x20 already set before
the call, deep 0 ms x2); what changed (section 24); expected and must-not lines from section 24 (incl.
the per-class reading table 24.7) plus r22's that still hold; open items; what to pull afterwards (pstore
first); run line: harness 18f as r22 with EXPECT_IMG_SHA256 = the new recovery.img sha256,
EXPECT_CAP_SHA256 = ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check),
RETURN_SECS=600, 470 s. "Contains device data: do not publish". Run mode: UNATTENDED under the standing
idle rules; notify the owner only if a forced restart is needed.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18-r22 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction, diff vs r22, verify result, shim-repro result, PC dir
contents.
