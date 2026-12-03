# Brief: pack the next sleep test, int16-sleepu-r20 (pack + verify; no phone, no kernel build)

## What r20 is
- Kernel: branch uart-a at 26c8e3a8f in /mnt/ssd/r13-sol (= r19's f8a1142e3 + the BT UART resume fix (Sol 20bc4ea51 + Opus follow-ups, simplified; sleep-1.md section 21; Sol uart-a R5-R8, R8 APPROVE); r19 was r18's resume-a
  214d6419d + the deep-resume GPIO pad restore before the pad retention release, its fault paths, the
  RC0 deep resume pin line and the trial watch's in-flight/PM-task lines; sleep-1.md section 20, Sol
  review rounds R1-R4+). Built Image in /mnt/ssd/r13-sol-out (sha256 eb45c870709f6719592568f42cde4ef111eb09bb5ff4cdd178a901388e79de5e, 33808392 bytes expected). Do not rebuild:
  verify the out dir's Image matches, and that `make` would have nothing to do is NOT required.
- Make a ko dir /mnt/ssd/int16-tools/ko-sleepu-r20 with Image, vmlinux, System.map, .config copied from
  /mnt/ssd/r13-sol-out, SHA256SUMS and a short PROVENANCE (branch, HEAD, worktree clean, Image/vmlinux/
  System.map/config sha256). Symbols stay with the Image. /mnt/ssd has ~0.5 GB free: one ~76 MB copy is
  fine, nothing more.
- DTB: unchanged from r18 v3 (24471cfc20d188fbbb7c066092ef87dcfa079a7d012d8c2691a6d9b4731be217): no DT
  change in uart-a. Prove it: build-dtb.sh of uart-a's sleepu DTS reproduces it byte for byte.
- Everything else as r18 v3: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.

## How
Same method as r19 (gekko /mnt/ssd/int16-tools mk19.py, mkko-r19.sh, pack-su-r19.sh, verify-su-r19.py,
shim-repro-su-r19.py and their logs). Make the r20 versions; verify must PASS with the same strict
rules (every differing loader byte explained; if the Image size differs from r18's 33808392, account for
the shift as r15->r16 / r17->r18 did). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r20. Verify that the new Image
contains the r19 strings from sleep-1.md 20.4 (e.g. "GPIO pads restored before the CAL exit",
"RC0 deep resume pins", "GPIO outputs' DAT after the pad retention release") and r18's watch strings.
Copy recovery.img + manifest.json to C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r20\ with
SHA256SUMS and a PROVENANCE.txt modelled on ..\int16-sleepu-r18\PROVENANCE.txt: current-pack header line
first; why r19 (r18 result: int16-sleepu-r18-run-20261126-092728, deep resume BT UART storm, PCIe RC0
link down, madera IRQ 109, automatic return worked); what changed (sleep-1.md 20 summary); the expected
lines and must-not lines from sleep-1.md 20.4 verbatim-in-substance plus r18's (a)/(b) expectations that
still hold; what to pull afterwards (pstore first: dmesg-ramoops-0 raw deflate, pmsg-ramoops-0); the run
line: harness 18f as r18 with EXPECT_IMG_SHA256 = the new recovery.img sha256, EXPECT_CAP_SHA256 =
ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a (check), RETURN_SECS=600, 470 s. Note:
run ATTENDED. "Contains device data: do not publish".

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never `git worktree remove`;
rm -rf only literal paths you created. Do not modify r18 files/dirs (new names only). No phone access;
never type `adb`. Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB reproduction, verify result, shim-repro result, PC dir contents.

## r20 specifics (override the above where they differ)
- Compare against r19 (pack-romram-int16-sleepu-r19, recovery.img ba2a21f8...): Image same size
  expected (33808392) -> only the Image, header id and build date should differ; prove as r19 did.
- r20 strings to check in the Image (sleep-1.md 21.4 and 21.8): the UART startup register line(s)
  before request_irq (UINTP/UINTSP/UINTM/UCON/ULCON/UFSTAT/UMSTAT, then UINTP/UINTSP after the clear)
  and the -EIO/read-back failure lines; r19's pad/RC0 strings still present.
- PROVENANCE: why r20 = r19 result (int16-sleepu-r19-run-20261126-121849: pads + RC0 + madera fixed;
  BT UART storm at request_irq in s3c64xx_serial_startup during uart_resume_port); expectations from
  sleep-1.md 21.4 as updated by 21.8, plus r19's 20.4 lines that still hold; the documented residuals
  (21.5). Run ATTENDED.
