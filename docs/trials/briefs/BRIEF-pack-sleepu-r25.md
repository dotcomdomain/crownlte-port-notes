# Brief: pack the next sleep test, int16-sleepu-r25 (pack + verify; no phone, no kernel build)

## What r25 is
- Kernel: branch deepret-a at HEAD (9d586e41c unless told otherwise; Image from 27a57c740; check `git log -1` and a clean
  worktree) in /mnt/ssd/r13-sol (= r24's wakewin-a 7096257a1 + pstore crumbs, the deep resume order as 4.9 (CAL exit right after the
  firmware returns, then the CL0 re-arm), and the TRIAL-ONLY AP RTC backup wake at +20 s; sleep-1.md
  section 26; Sol deepret-a reviews). Built in /mnt/ssd/r13-sol-out:
  Image sha256 3ed07d36b498d68a1f23939fa0fc5b2651d42405c6c95f8225399406c42847be (33808392 bytes
  expected; if the size differs, account for it in the loader layout). Do not rebuild; verify the hash;
  the Image must be the one built from deepret-a's last code commit (version string / timestamps vs the
  commits, vmlinux objcopy reproduces it; later commits doc-only). If not, STOP and report.
- DTB UNCHANGED from r22-r24: /mnt/ssd/wake31-a-out/sleepu-wake31-a.dtb sha256
  83a66b3d6a30adf52a0997262692a369455989c6573f2fcb38e2f53bcc791687. Prove it: build-dtb.sh
  (/mnt/ssd/int14-tools/romram-src/build-dtb.sh) of deepret-a's sleepu DTS reproduces it byte for byte.
- ko dir /mnt/ssd/int16-tools/ko-sleepu-r25: Image, vmlinux, System.map, .config and the sleepu DTB,
  SHA256SUMS, short PROVENANCE (branch, HEAD, clean worktree, all hashes). Symbols stay with the Image.
- Everything else as r24: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r24 (gekko /mnt/ssd/int16-tools: the r24 versions of mkko, mk*.py, mkverify, mkshim and
their outputs/logs). Make the r25 versions; verify must PASS with the same strict rules (every differing
loader byte explained; vs r24 only the Image may differ). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r25. Check the new Image contains the
r25 strings (sleep-1.md 26: the crumb texts, the wdt deep_return note, the AP RTC TRIAL ONLY lines)
and that r24's lines (window, BT_WAKE, trial mask), r23's three lines, r22's lines, r21's codec line, r20's UART, r19's pad/RC0 and r18's watch strings are still
there. Copy recovery.img + manifest.json to
C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25\ with SHA256SUMS and a PROVENANCE.txt
modelled on ..\int16-sleepu-r24\PROVENANCE.txt: current-pack header first; why r25 (r24 result,
int16-sleepu-r24-run-20261127-002516: first non-aborted deep entry never returned, dark ~19 min, forced
restart; pmsg ends at 202.879 s); what changed (section 26); expected and must-not lines and the crumb
reading tables from section 26 (26.7) plus r24's that still hold; open items; what to pull afterwards (pstore
first); run line: harness 18f as r22 with EXPECT_IMG_SHA256 = the new recovery.img sha256,
EXPECT_CAP_SHA256 = ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check),
RETURN_SECS=600, 470 s. "Contains device data: do not publish". Run mode: ATTENDED (owner nearby, says "go"; a forced
restart Power + Volume Down may be needed). After any forced restart: pull pstore (pmsg-ramoops-0 with the
crumbs) and /proc/last_kmsg PMIC_PWRONSRC FIRST.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18-r24 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction, diff vs r24, verify result, shim-repro result, PC dir
contents.
