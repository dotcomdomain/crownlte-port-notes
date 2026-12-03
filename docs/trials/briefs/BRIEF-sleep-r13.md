# Brief: sleep round 13 kernel fix (UFS reset notice aborts system suspend)

You are one of two independent coders given this same brief. Work only in your own worktree and
build directory. Do not look at the other coder's worktree.

## Project and hosts
- Linux 6.12 port to a Samsung Galaxy Note9 (Exynos 9810, "crownlte"). Goal: a daily-driver kernel.
- Build host "gekko": from this Windows PC use Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`.
  4 cores, shared with other work: use `make -j2`. Run each build in the foreground, at most 10 min
  per call (repeat the make if it needs longer; never background a build and end your turn).
- Work only under /mnt/ssd (root disk full; /mnt/ssd has ~9 GB free: keep your total under 2.5 GB).
  Keep /dev/shm use tiny. NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-*, or any QEMU VM.
  Never run `git worktree remove`. `rm -rf` only literal paths you created.
- Reference only (read-only): 4.9 vendor kernel that runs the phone's daily OS, /root/crownlte-hid-kernel.

## Base
- Kernel repo: the repo behind /mnt/ssd/ufsq (`git -C /mnt/ssd/ufsq rev-parse --git-common-dir`).
- Base commit: 6f98cf1a5 (branch crownlte-ufs-query-guard; reviewed and approved UFS query guard on
  top of crownlte-integration-16 e98ad47f0). Create your worktree from it:
  `git -C /mnt/ssd/ufsq worktree add -b sleep-r13-<you> /mnt/ssd/r13-<you> 6f98cf1a5`
  where <you> is given in your task line (opus or sol).
- Kernel config: the r12 sleep trial kernel was built in /mnt/ssd/int16-tools/ko-sleepu-r12 (find
  its .config there or in its build log). Build out-of-tree into /mnt/ssd/r13-<you>-out with that
  config (`make O=... olddefconfig` must not change it except for options your change adds). The
  manifest of the r12 pack names the DTB `exynos9810-crownlte-romram-v23a-int16-sleepu.dtb`; you only
  need the Image (and any DTB you change).

## The problem (diagnosed; read it all)
Evidence: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r12-run-20261123-225751\
(run-sheet-evidence.txt, and serial-ready.bin: use `grep -a`; do not copy MAC addresses, serials,
calibration or EFS data anywhere). A trial boot tried 4 system suspends (3 s2idle, 1 deep). Each
one: freeze OK, the UFS device W-LUN suspend (START STOP UNIT, power condition 3 = PowerDown, link
off) returned 0, but during the device-suspend phase the kernel sent a NETLINK_KOBJECT_UEVENT
`change@/devices/platform/soc@0/11120000.ufs/host0/target0:0:0/0...` to ~9 listeners; a vendor HAL
holds an EPOLLWAKEUP epoll on that socket, so the wakeup check aborted the suspend (-EBUSY).
Serial sequence numbers per window: entry 7546/9997/12776/15222; uevent deliveries 7581-7589,
10021-10030, 12819-12827, 15264-15272; W-LUN suspend OK 7590/10028/12828/15273; HAL pending
7591/10031/12829/15274.

Leading diagnosis (inferred, not yet proven at the sender; the netlink log keeps only 63 bytes):
- The first SSU of each suspend hits a pending UNIT ATTENTION, ASC 0x29 (power on / reset
  occurred), left by the device reset that the link-off resume path does after the previous wake.
  `scsi_check_sense()` -> `scsi_report_sense()` queues SDEV_EVT_POWER_ON_RESET_OCCURRED and
  `schedule_work(&sdev->event_work)`; `scsi_evt_thread()` -> `scsi_evt_emit()` sends KOBJ_CHANGE
  with SDEV_UA=POWER_ON_RESET_OCCURRED (drivers/scsi/scsi_error.c ~469-559, scsi_lib.c ~2615-2691).
  UFS sets `silence_suspend`, so no warning is printed. The SSU then succeeds on retry
  (`ufshcd_execute_start_stop()` retries).
- 4.9 differs: it sets `wlun_dev_clr_ua` at init and issues REQUEST SENSE to clear the UA before
  the next power-mode command, and its SCSI sense decoder emits no uevent for ASC 0x29.
- The same thing would happen on the daily (non-trial) kernel: same PM level 5 (PowerDown + link
  off), same HAL. So the real fix must not be trial-only.
- Separate finding: the three `diagnostic rejects SCSI opcode 1b` lines (seq 15854-15859) belong to
  the shutdown SSU during the deadline reboot, outside the system-sleep exception: expected, keep.

## What to implement (one commit per item, in this order)
1. Trial-only identification, so the next run proves the cause at the sender. Gated by the existing
   trial gating used for the other `crownlte trial:` diagnostics (DT /chosen property style already in
   the tree; find how `crownlte,trial-wakeup-names` is gated and follow that pattern). Bounded and
   rate-limited, printk_deferred where called in atomic/PM context:
   - in `kobject_uevent_env()`: for KOBJ_CHANGE on a kobject under the UFS host (11120000.ufs), log
     the full devpath, the caller (%pS of the return address or the subsystem), and the SDEV_UA /
     SDEV_MEDIA_CHANGE-style keys present in the env (no other env content);
   - in `scsi_check_sense()` (or `scsi_report_sense()`): when it queues an sdev event, log H:C:T:L,
     the CDB opcode, and sense key/ASC/ASCQ, and whether the system is in a suspend transition.
   Expected confirmation on the next run: `1b` on 0:0:0:49488 with 06/29/xx just before the
   SDEV_UA=POWER_ON_RESET_OCCURRED change event.
2. The fix, NOT trial-gated (it must also work in the daily kernel), limited to UFS SCSI devices:
   deliver the SCSI device-event work for UFS LUNs (including the device W-LUN) on a freezable
   workqueue (`system_freezable_wq`) instead of `system_wq`, at both scheduling sites
   (`scsi_report_sense()` path in scsi_error.c and `sdev_evt_send()` in scsi_lib.c), so a reset notice
   raised during a system suspend is emitted after thaw instead of during the suspend. Mark the
   devices from the UFS driver (e.g. a per-sdev flag set in `ufshcd_slave_configure()` /
   the 6.12 equivalent `ufshcd_device_configure()`; keep the SCSI core change generic and minimal: a
   flag in struct scsi_device, default off, so non-UFS devices behave exactly as upstream).
   Check: a work item already queued on system_wq before the freeze still runs normally; flush/cancel
   paths in device removal (`scsi_device_dev_release`, `__scsi_remove_device`, etc.) still use the
   right workqueue (cancel_work_sync works for any wq, but flush_workqueue on system_wq would not
   cover it: find every flush of event_work); the notification is still delivered after resume.
   If you conclude the 4.9-style alternative (clear the UA with REQUEST SENSE right after the
   resume-time device reset, before user space can see it) is clearly better, implement THAT instead
   and justify it in the report; do not implement both.
3. Tighten the existing system-sleep START STOP UNIT exception of the read-only diagnostic guard
   (`ufshcd_crownlte_pm_ssu()` or wherever the guard allows SSU; find it near the
   "diagnostic rejects SCSI opcode" message): allow it only for the actual UFS device W-LUN, only
   for a PM-tagged request (RQF_PM or the 6.12 equivalent), only with zero data length, and only for
   the no-data CDB form with a power condition (no LOEJ/START combinations beyond what ufshcd itself
   sends). Everything else stays rejected. The guard's purpose: the trial kernel must never write user
   data or change persistent device configuration; a volatile power-mode transition with no data is
   the only exception.

Do not change anything else. No DT changes are needed unless your trial gate requires one (say so).

## Verification you must do
- Build the Image with -j2 (W=1 for the files you touched: no new warnings).
- Show `git diff 6f98cf1a5 --stat` and keep the total small (target under ~120 changed lines
  outside comments; if you need more, explain why).
- If the tree has host-side tests or models for the UFS guard (look under /mnt/ssd/ufsq-tools and in
  Documentation/crownlte for the guard's model/mutant scripts), run them and extend them for item 3
  (accept: device W-LUN + PM + no data + power condition; reject each single deviation). Report counts.
- Reason through the suspend/resume ordering for item 2 in the report: where the event is queued,
  when the freezable wq is frozen and thawed relative to dpm_suspend/dpm_resume and the HAL's
  epoll, and why no uevent can now be emitted between freeze and thaw for UFS LUNs.

## Commit rules
`git -c user.name=dotcomdomain -c user.email=317692994+dotcomdomain@users.noreply.github.com commit -F <msgfile>`;
the message ends with a blank line and the co-author line for your model:
- Opus: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`
- Sol: `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`
Do not push. Re-read generated command lines (sed, quoting) before running them.

## Report (under 80 lines)
Worktree, branch, commit hashes with one-line subjects, `git diff 6f98cf1a5 --stat`, Image path and
sha256, test/model results, the ordering argument for item 2, what the next phone run must show to
confirm each item, and any risk to the daily kernel.
