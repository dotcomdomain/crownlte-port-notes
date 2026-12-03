# Runner brief: phone trial int16-sleepu-r25b = the r25 pack re-run, USB cable pulled before the deep step (ATTENDED)

You run ONE reversible RECOVERY trial on the owner's Galaxy Note9 (serial <SERIAL> ONLY;
never touch emulator-5554 or any other device) and report the evidence. ATTENDED: the owner is next
to the phone, said "go", and will pull and replug the USB cable when the lead tells them to. You
cannot message the lead mid-run: the LEAD watches a PC-side file and talks to the owner. You keep
running as for r25 and never act on the cable yourself.

Why (sleep-1.md 27.5 / 27.6, gekko /mnt/ssd/r13-sol, branch deepdark-a d1bfc81ad): r24 and r25 went
dark in SYS_SLEEP with the last crumb `smc`. A PC USB host on the connector during SYS_SLEEP is the
only firmware-side suspect that can be removed without code: 4.9 never sleeps with a PC host, and
the trial DT lifts that rule with `samsung,trial-deep-on-usb-host`. r25b changes nothing on the
phone. It runs the same pack with VBUS removed after step 1 and before step 2 (deep).

## Read first
- C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-run-sleepu-r25.md: rules, preconditions, the
  "r25 specifics" section and the report items. All of it applies except where this file differs.
- C:\Users\Patrick\tools\trial-romram-20261104\RUN-SHEET-sleepu-r12.md: procedure, greps, verdicts,
  "If the phone hangs".
- C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25\PROVENANCE.txt: expectations, crumb
  reading tables, "Reading caveats (Sol R4)". Apply them unchanged.
- The r25 run dir, as the layout and script example:
  C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25-run-20261127-083618\ (launch-r25.sh,
  pull-pstore.sh, evid-r25.sh, rs-block*.sh, hang-state.txt).

## Pack, command, run dir (unchanged from r25)
- Pack: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25 (verify its SHA256SUMS first).
  recovery.img MUST be 02ae805db302f73741581ae8cdc6dd19063dd0e8d56d94c39cb755c99f53ef8a.
- Run dir: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25b-run-<yyyymmdd-hhmmss>\.
  Copy the pack files into it, plus launch-r25.sh, pull-pstore.sh, evid-r25.sh and rs-block1..3.sh
  from the r25 run dir, unchanged (they take the run dir as their argument).
- Command: `nohup bash <run dir>/launch-r25.sh <run dir>`, exactly as r25. That is harness 18f
  run-trial.sh with RETURN_SECS=600, 470 s capture, romram-capture.ps1 and the romram-sleepu.ps1
  helper at `capture 470s`, with
  EXPECT_IMG_SHA256=02ae805db302f73741581ae8cdc6dd19063dd0e8d56d94c39cb755c99f53ef8a and
  EXPECT_CAP_SHA256=ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a. Check that
  value against the capture script's actual sha256; if it differs, stop and report.
- Write launch-pid.txt and preconditions.txt as r25 did. Note whether Wi-Fi and BT are on (on, as r25).

## Preconditions (read only, right before the start; any failure: do not start, report)
adb shows the phone as `device`; mWakefulness=Asleep; USB powered: true; battery level >= 30%
(estimate below); mCallState=0; RECOVERY 8763860c (the harness preflight checks it); the cable is
the direct one, in the phone. Write the PC clock time of the start into preconditions.txt.

## Timeline from r25's real timings (PC clock; T1 = when the step 1 PASS line first appears)
- s2idle entry: boottime 111.76 s. The USB link drops (capture.log `port COM4 at 147.9s`).
- Step 1 PASS line `[ 112.147] sleep: trial plan: step 1/2 attempt 1: want s2idle 15 s: ...
  suspended 14081 ms ... : PASS`. Its printk time stands still in s2idle; its real boottime is
  about 126.2 s. It reaches the PC when the link comes back (capture.log `port COM7 at 163.2s`), at
  about 08:39:50 = T1.
- Deep request `[ 202.330] sleep: deep request: deep allowed (BC_STATUS 129, ...)`: boottime about
  216.4 s. The link drops at capture.log `port COM4 at 252.9s`, about 08:41:20 = T1 + 90 s.
  hang-state.txt's "08:41:08" left out the 14 s s2idle offset.
- The gap from the PASS line to the deep request was 90.1-90.6 s in every run r20-r25 (printk
  112.1 -> 202.3 s; no suspend in between). The deep step is Android's next autosuspend, not a timer
  (exynos9810-sleep.c:2536-2548), so the gap is repeatable but not guaranteed.
- PID1's deadline restart: boottime 420 s, about T1 + 294 s, only if the phone is awake to run it.
- Harness return deadline: reboot-start (trial-progress.log) + 470 + 15 + 600 s, about T1 + 15.4 min.
  r25 printed `PHONE DID NOT RETURN` at 08:55:13.

## The unplug signal (LEAD procedure: read only, no adb, never write into the run dir)
The capture appends the serial stream live to `<run dir>\serial-ready.bin` and flushes after every
read (romram-capture.ps1:19, :47). The file is shared for reading. capture.log has no serial
lines, only port events. Poll every 1-2 s (Git Bash, RD = the run dir):
- UNPLUG NOW (start of the window): the first match of
  `grep -a -m1 -E 'sleep: trial plan: step 1/2 attempt [0-9]+: want s2idle 15 s: .*: PASS' "$RD/serial-ready.bin"`.
  Note the PC clock time: T1. Tell the owner "pull the cable out of the phone now, touch no key".
  The window is T1 + 5 s to T1 + 60 s.
- TOO LATE, DO NOT UNPLUG: T1 + 60 s has passed without the pull, OR any match of
  `grep -a -m1 -E 'sleep: deep request: deep allowed|PM: suspend entry \(deep\)|sleep: trial plan: step 2/2' "$RD/serial-ready.bin"`
  appears before the pull. That leaves about 30 s of margin before r25's T1 + 90 s deep request. A
  pull during the suspend entry is a different experiment (abort sources, below).
- Step 1 ends other than PASS (`... step 1/2 attempt N: ...: INCONCLUSIVE` or `FAIL`): do not
  unplug. The run is not r25-like; handle it as TOO LATE.
- Confirming the pull on the PC: within about 1 s capture.log gets `port: Exception calling "Read"
  ...` and then `port COM4 at <t>s` (romram-capture.ps1:45, :62-64, :9-17). Between T1 and the deep
  request the phone is awake and the link should stay up, so a drop in that window is the pull. Note
  its capture time (t), and pass the owner's clock time of the pull to the runner afterwards.
- TOO LATE means the run repeats r25 with the cable in. It is ABORTED, not a useful re-run: r25
  already showed `smc` last with the cable in, and a repeat adds nothing for 27.5 1.2. The owner
  holds Power + Volume Down (~10 s) at once, rather than waiting ~15 min dark. The runner follows
  Path A or B below as the harness ends. pstore first anyway: the crumbs say whether the deep
  entry had begun. Then the lead schedules r25b again.

## What the owner does (the lead relays)
1. At "unplug now": pull the cable out of the PHONE end. Press no key; Power is a wake EINT and
   turns the screen on. Note the clock time.
2. If the screen lights up at the pull (Lineage's wake-on-plug setting may do that; not checked):
   press Power once to turn it off, note the time and tell the lead. Android then starts the deep
   step on its own later. It counts only if it starts before PID1's 420 s deadline (the evidence
   shows it).
3. Then leave the phone alone with the cable out until T1 + 6 min (the lead calls it). Watch the
   screen. A Samsung logo or the Lineage boot animation means it returned BY ITSELF; note the time.
   The PID1 restart comes at about T1 + 5 min; a CL0 self-reset would come earlier.
4. At T1 + 6 min: replug the cable (phone end), whether it returned or is dark. Press no key. Note
   the time. Do not replug earlier: while the trial runs, a replug brings back the host, and with
   it the r25 condition, for any later deep cycle (the plan's deep retries, or Android's next
   suspend after `trial plan: done`).
5. Still dark when the runner reports PHONE DID NOT RETURN (RETURN_SECS, about T1 + 15.4 min):
   first a short Power tap (note whether it woke the phone), then Power + Volume Down ~10 s. Note
   which one worked.

## What the harness and capture do (you need not act on it)
- The pull: the capture loses COM7, retries every 300 ms and keeps going until 470 s, then prints
  `done bytes=... probeSent=True` and exits 0 (romram-capture.ps1:31-68, capture-launcher.ps1:124-127).
  The runner logs `capture exited ... before its deadline` and `capture done (rc 0)`, the same as
  r25 (run-trial.sh:564-574, 595-612). No capture failure follows from the pull.
- The wait for Lineage (run-trial.sh:615-627) polls `adb get-state` on the USB serial (:103, :116).
  A phone that is back on Lineage but unplugged is "not online".
- Replugged before the deadline (Path A): the harness waits for boot_completed. It pulls
  first-return-pmsg.bin and reset-reason.txt BEFORE its restore (:635-636). It requires a new boot
  id (:638-649), restores and verifies RECOVERY (:653) and exits 0.
- Not online at the deadline (Path B): `PHONE DID NOT RETURN`, exit 3 (:627). Its exit restore
  finds no phone and writes nothing (:222-224, :354-357). The verdict reads `RECOVERY MAY BE ARMED`
  with the handoff "restore-after-hang.sh once the phone is back on 4.9 with a NEW boot id" (:168),
  as r25. That is the expected rc 3 for a dark phone. It does not forbid the later restore:
  restore-after-hang.sh confirms the reboot of the earlier boot and restores, as on r25
  (restore-after-hang.out lines 4-8).
- A replug in the last seconds before the deadline can let the exit restore succeed. That is
  harmless: no reboot, and pstore stays readable until the next reboot. first-return-pmsg.bin is
  then missing, so pull-pstore.sh does it.
- Never start restore-after-hang.sh while the phone is unplugged or dark: it waits 15 min and then
  points at Odin (restore-after-hang.sh:5-8). It refuses while run-trial.sh still owns the phone.

## After the return, in this order
- Path A (harness rc 0 or 1, final verdict `RECOVERY restored (verified 8763860c...)`): after the
  harness has exited, run pull-pstore.sh <run dir> FIRST (pmsg-ramoops-0 = the crumbs; dmesg record
  new or still the 2026-11-26 12:24 one?). Then save the `PMIC_PWRONSRC` and `PWRONSRC in PARAM`
  lines of /proc/last_kmsg and sec_debug.rst_stat to reset-reason-after-return.txt (as r25's
  reset-reason-after-hang.txt). Then `restore-after-hang.sh --status`, then evid-r25.sh <run dir> >
  run-sheet-evidence.txt.
- Path B (rc 3): STOP and report the exact state at once, as r25's hang-state.txt did (the lead
  needs it for step 5). Once the phone is on Lineage again (by itself and replugged, or after the
  owner's keys): pull-pstore.sh FIRST and the PWRONSRC lines, then restore-after-hang.sh (new boot
  id), then --status, then evid-r25.sh.
- PWRONSRC: 0x08 MRST = the key combination; 0x01 PWRON = the Power key. A return by itself must
  not read 0x08.

## Reading (the crumbs decide; the screen alone does not)
First check that the cable really was out at the deep entry. The step-2 line `sleep: deep request:
deep allowed (BC_STATUS <b>, OTG host 0, ...)` must show <b> without bit 7 (VBUSDET, 0x80): e.g. 0,
not 129 = 0x81 as on r25 (exynos9810-sleep.c:981; exynos9810-sleep.h:299-309). It is in
pmsg-ramoops-0 if the run went dark (r25: pmsg line 26), and in serial-ready.bin only if the trial
was still running at the replug. If it was rolled out of pmsg, use the pull time against T1 and the
capture.log drop. BC_STATUS with 0x80 = the cable was still in = an r25 repeat, not r25b.
- RETURNS BY ITSELF with the deep try's crumbs past `smc` (`ret`, `back`, ... `done`), the step-2
  line `slept+1 ... suspended` about 15000 ms (or the AP RTC about 20 s, PROVENANCE tables), and
  `smc stat=0/0`: the PC USB host is the cause (27.5 1.2). It is a trial-only problem (the daily DT
  keeps 4.9's veto and host hold). Deep trials then go cable-out, or use a sleepu DT without
  `samsung,trial-deep-on-usb-host`. Classify the wake with PROVENANCE's table: bit 0 with about 15 s
  = PMIC alarm, bit 1 = AP RTC.
- DARK with `smc` as the last crumb of that deep try (cable out proven): 1.2 is EXCLUDED. 1.1 (CP),
  1.3 (TEE) and 1.4 (PDN states) remain (27.6).
- Dark, but a crumb past `smc` (`ret`/`back`/`pads`/`cal`/`dat`/`tick`/`wdt`/`sys`/`rtc`): it WOKE
  from SYS_SLEEP with the cable out (1.2 implicated for the wake), and a resume hang followed. Read
  it with PROVENANCE's last-crumb table.
- Woken by the owner's Power tap (`back` stat bit 0, sleep length not about 15 s, the tap
  reported): SYS_SLEEP can be left with the cable out (1.2 implicated). The alarm path stays
  unproven.

## Misreading guards (sleep-1.md 2.5, 27.3; trial DT as booted in r25)
- No wake path from the cable. The MAX77705 USB-C/charger interrupt is not requested (`G-USBC-IRQ
  closed (polling 500/100 ms)`, `G-USBC-IRQ top-level mask closed`: r25 serial lines 1295, 1310).
  Its poll is a workqueue, frozen in suspend. The trial drops the USB host-session hold
  (`TRIAL ONLY (samsung,trial-deep-on-usb-host): no USB host-session wakeup hold`, muic.c:2538). The
  battery monitor has no wakeup hold (`trial-suspend-on-charger`). The S2MPS18 IRQ (gpa0-1) carries
  only the RTC alarm. The SYS_SLEEP PMU wake bits are EINT, 7, 8, 15, 20-27, 29 (CP mailbox,
  CHUB/VTS) plus bit 1 (AP RTC) for this cycle; none is USB/VBUS. So neither the pull nor the replug
  can wake or abort the deep sleep itself. A phone that lights up within seconds of the replug is a
  FINDING to report, not "returned by itself".
- An unplug uevent / health-HAL NETLINK wakeup (r7: `PM: Pending Wakeup Sources:
  NETLINK-15:android.hardwar:...` after `USB_STATE=DISCONNECTED`, RUN-SHEET-sleepu-r12.md:43-46)
  aborts only a suspend in progress. It shows as `aborted+1` / RETRY in the step-2 line with NO
  crumbs for that attempt (crumbs start at .enter, exynos9810-sleep.c:1887). The plan retries about
  90 s later (r20-r23 attempt 2 at about 292 s). Read the attempt that reached `smc`, not the
  aborted one. That is why the window ends at T1 + 60 s.
- `deep cycle: early return` / 0 ms with `smc stat` non-zero = a wake already pending at the call,
  not a full SYS_SLEEP (27.2). It says nothing about 1.2, whatever happens next.
- `deep request: s2idle instead, vetoes usb-unknown` (BC_STATUS read failed) or `deep refused: USB
  PHY PMU ... not isolated` (exynos9810-sleep.c:1123; dwc3 takes the same suspend path without a
  host, so this is not expected) = no SMC (`s2idle+1` or `refused+1`). Not a reading.
- WAKEUP_STAT bits other than 0/1 in `back` = CP mailbox, CHUB/VTS or another listed source. Not
  the cable.

## Battery
r25 at idle, screen off, cable in: +138..+200 mA net while charging at cc 450 mA, so the load is
about 250-310 mA. Boot peak: c=-775 mA. Full charge about 2935 mAh. Ten minutes cable-out awake:
about 50 mAh (1.7%); worst case at the boot peak about 130 mAh (4.5%). A dark SYS_SLEEP should
draw less. A start at >= 30% is ample; r25 started at 100%.

## Report (under 40 lines)
Start/end times; T1, the pull time (owner and capture.log), the screen reaction to the pull, the
replug time, and whether and when the phone returned by itself; any key pressed and which worked;
harness rc and the RECOVERY verify line. Then: the step-1 line; the step-2 `deep request` line with
BC_STATUS; per deep try the r25 items (crumbs verbatim from serial or pmsg, last crumb, suspended
ms, AP RTC ticks at ticcksel=4, `back` WAKEUP_STAT, the PMIC alarm line with its arm number and
timestamp, the wdt note, the AP RTC lines, thaw/watch, plan verdict, `trial plan: done`);
PMIC_PWRONSRC; the reading above and the guard that applies; Bluetooth/Wi-Fi after; battery at
the end; evidence dir path.
