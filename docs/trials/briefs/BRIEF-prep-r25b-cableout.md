# Brief: prepare the r25b run (r25 pack re-run with the USB cable pulled before the deep step)

Analysis and brief-writing only: no phone access, never type `adb`, no pack changes, no harness edits.

## Why
sleep-1.md 27 (gekko /mnt/ssd/r13-sol, branch deepdark-a d1bfc81ad) ranks the USB host attached during
SYS_SLEEP as the only firmware-side candidate removable without code (4.9 never sleeps with a PC host;
the trial DT bypasses that via `samsung,trial-deep-on-usb-host`). Plan: re-run the r25 pack unchanged
(C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25\, recovery.img sha256
02ae805db302f73741581ae8cdc6dd19063dd0e8d56d94c39cb755c99f53ef8a), ATTENDED; the owner unplugs the
cable after step 1 (s2idle) passes (~115 s after boot) and before the deep step (~200 s).

## Task
Read BRIEF-run-sleepu-r25.md, the r25 PROVENANCE/RUN-SHEET in the pack dir, the r25 run dir
(int16-sleepu-r25-run-20261127-083618: runner.out, capture.log, hang-state.txt for real timings), and the
installed harness in C:\Users\Patrick\tools (run-trial.sh, restore-after-hang.sh, rt-op.sh,
rt-journal.sh, capture-launcher.ps1, romram-capture.ps1). Answer with file:line:
1. What the harness and capture do when the USB link disappears mid-run on purpose (capture rc, runner
   verdict, journal state); whether anything can misfire (e.g. a restore attempted on a half-state, a
   verdict that forbids the later restore). What the PC does when the phone returns on its own while
   unplugged (PID1 deadline restart to Lineage), and when the owner replugs it.
2. Whether pulling the cable can itself change the deep step: USB disconnect uevent / gadget hold /
   charger-detach PMIC or charger IRQs as wake or abort sources in the trial DT; what each would look
   like in the crumbs (0 ms, abort line, `back` WAKEUP_STAT bits) so it is not misread. Check that the
   trial plan's deep step does not require VBUS (e.g. the deep gate refuses without the host).
3. Battery: the run needs >= 30% at start; estimate drain with the cable out for ~10 min.
4. The exact unplug window from r25's real timings (step 1 PASS line time vs deep entry time) and
   which serial line the runner should watch for to tell the lead "unplug now", plus a deadline after
   which the runner tells the lead "too late, do not unplug" (the run then repeats r25 and is aborted
   as a useful re-run or not - say which).
5. Write C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-run-sleepu-r25b.md: based on
   BRIEF-run-sleepu-r25.md with the hash twice, ATTENDED, the unplug signal procedure (a runner
   cannot message the lead mid-run, so the LEAD watches a PC-side file itself, read-only, no adb: name
   the exact file in the run dir that the capture appends live, the exact line/pattern for "step 1
   passed, unplug now" and for "deep step started, too late"; the runner just keeps running), what the owner does when the phone returns or stays dark (replug, then key
   combo only if still dark after RETURN_SECS), post-return order (pstore + PWRONSRC first, then
   restore-after-hang.sh, then evidence), and the reading: returns = USB host is the cause; dark =
   excluded. Include the misreading guards from item 2.

## Report (under 20 lines)
Answers 1-4 with file:line, the brief path and sha256, any blocker that makes the plan unsafe or
uninformative.
