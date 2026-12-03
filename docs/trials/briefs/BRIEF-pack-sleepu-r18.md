# Brief: pack the next sleep test, int16-sleepu-r18 (pack + verify; no phone, no kernel build)

## What r18 is
- Kernel: branch resume-a at 0e40589ef in /mnt/ssd/r13-sol (= r17's deep-b f3eb3d09c + the
  resume-stall watch, CL0 recovery and checked-SWRESET fallback, 3 fix rounds). Artifacts already built
  and saved in /mnt/ssd/int16-tools/ko-sleepu-r18-pre (SHA256SUMS, PROVENANCE there): Image
  8d54d7c483035b2ff7ec43c9a4d670f650ee386ef2562d0930f48b500a876282, sleepu DTB
  6f1a5760d17414c45601c200cb7705dd8c2cb345526569321c991bd16acdc457, vmlinux, System.map. Verify the
  hashes; do not rebuild. Use that dir as the ko dir (or copy into ko-sleepu-r18 if the pack script
  needs the usual layout; keep the symbols together).
- Everything else as r17: ramdisk 2ff23fe1, shim bbea9590, parent a8198be0, restore RECOVERY 8763860c.
  The DTB changed vs r17 (b54d20fe): new trial sleep-watch node + softlockup_panic=1 in bootargs +
  the trial CL0-in-s2idle property. Show the structural DTB diff vs r17 in the report (decompiled):
  only those may differ.

## How
Same method as r17 (gekko /mnt/ssd/int16-tools/mk17.py, pack-su-r17.sh, verify-su-r17.py,
shim-repro-su-r17.py and logs). Make the r18 versions; verify must PASS with the same strict rules
(every differing loader byte explained; Image same size as r17 so the layout should be identical, but
the DTB size may differ: account for it). Output
/mnt/ssd/host-builds/kernel-upgrade/rom-ram/pack-romram-int16-sleepu-r18. Copy recovery.img +
manifest.json to C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r18\ with SHA256SUMS and a
PROVENANCE.txt modelled on ..\int16-sleepu-r17\PROVENANCE.txt: what changed vs r17 (read
Documentation/crownlte/sleep-1.md section 19 in resume-a for the exact log line formats), the
expected outcomes: (a) healthy run: s2idle PASS, deep cycle completes with `thaw: done, 8 of 8`,
no `sleep watch:` STUCK lines; (b) an r17-type stall: soft lockup at ~20-24 s -> panic (or sleep
watch STUCK report at 60 s awake no progress) -> pstore dump -> checked SWRESET ~30 s later (or CL0
at 60 s) -> Lineage, i.e. the phone returns BY ITSELF within ~2 min; what to pull afterwards
(dmesg-ramoops-0 is raw deflate: zlib.decompressobj(-15); pmsg-ramoops-0), and which lines decide
the diagnosis (cpu0 HPPIR INTID, top IRQs, pending SPIs). "Contains device data: do not publish".
Run line: harness 18f command as r17 with EXPECT_IMG_SHA256 = the new recovery.img sha256, and a
note that this run should be ATTENDED (owner nearby) because it is the first test of the automatic
return.

## Rules
gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`. /mnt/ssd ~0.9 GB free: keep new dirs
small (no second copy of the 76 MB ko dir if avoidable). NEVER touch /mnt/ssd/ci-sandbox,
/root/ci-sandbox-* or any QEMU VM; no recursive greps over all of /mnt/ssd; never
`git worktree remove`; rm -rf only literal paths you created. No phone access; never type `adb`.
Never print device data; hashes only.

## Report (under 20 lines)
Image/DTB/recovery.img sha256, DTB diff vs r17, verify result, PC dir contents.
