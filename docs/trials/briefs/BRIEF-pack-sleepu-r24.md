# Brief: pack the next sleep test, int16-sleepu-r24 (pack + verify; no phone, no kernel build)

## What r24 is
- Kernel: branch wakewin-a at HEAD (7096257a1 unless told otherwise; Image from 6c5a69dd2; check `git log -1` and a clean
  worktree) in /mnt/ssd/r13-sol (= r23's wakeclr-a 1c6c5ccf5 + the entry-window instrumentation, the DAILY BT_WAKE fix
  (BT_WAKE low at .suspend_noirq / high at .resume_noirq, deep only) and the TRIAL-ONLY 0x644 |= 0x18
  mask on the plan's deep retry; sleep-1.md section 25; Sol wakewin-a reviews). Built in /mnt/ssd/r13-sol-out:
  Image sha256 d7b4f07725d8cffae9733af4a2e01c0d5d3e94b4cbe076dbe423ad17e7861b7e (33808392 bytes
  expected; if the size differs, account for it in the loader layout). Do not rebuild; verify the hash;
  the Image must be the one built from wakewin-a's last code commit (version string / timestamps vs the
  commits, vmlinux objcopy reproduces it; later commits doc-only). If not, STOP and report.
- DTB UNCHANGED from r22/r23: /mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb sha256
  83a66b3d6a30adf52a0997262692a369455989c6573f2fcb38e2f53bcc791687. Prove it: build-dtb.sh
  (/mnt/ssd/int14-tools/romram-src/build-dtb.sh) of wakewin-a's sleepu DTS reproduces it byte for byte.
- ko dir /mnt/ssd/int16-tools/ko-sleepu-r24: Image, vmlinux, System.map, .config and the sleepu DTB,
  SHA256SUMS, short PROVENANCE (branch, HEAD, clean worktree, all hashes). Symbols stay with the Image.
- Everything else as r23: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r23 (gekko /mnt/ssd/int16-tools: the r23 versions of mkko, mk*.py, mkverify, mkshim and
their outputs/logs). Make the r24 versions; verify must PASS with the same strict rules (every differing
loader byte explained; vs r23 only the Image may differ). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r24. Check the new Image contains the
r24 strings (sleep-1.md 25: the per-cycle window line, the BT_WAKE line, the two TRIAL ONLY mask lines)
and that r23's three lines, r22's lines, r21's codec line, r20's UART, r19's pad/RC0 and r18's watch strings are still
there. Copy recovery.img + manifest.json to
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r24\ with SHA256SUMS and a PROVENANCE.txt
modelled on ..\int16-sleepu-r23\PROVENANCE.txt: current-pack header first; why r24 (r23 result,
int16-sleepu-r23-run-20261126-230939: status 0/0 at the .prepare_late clear, 0x80000000/0x8 again by the
call, deep 0 ms x2); what changed (section 25); expected and must-not lines from section 25 (incl. the
r24 outcome table 25.8) plus r23's that still hold; open items; what to pull afterwards (pstore
first); run line: harness 18f as r22 with EXPECT_IMG_SHA256 = the new recovery.img sha256,
EXPECT_CAP_SHA256 = ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check),
RETURN_SECS=600, 470 s. "Contains device data: do not publish". Run mode: UNATTENDED under the standing
idle rules; notify the owner only if a forced restart is needed.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18-r23 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction, diff vs r23, verify result, shim-repro result, PC dir
contents.
