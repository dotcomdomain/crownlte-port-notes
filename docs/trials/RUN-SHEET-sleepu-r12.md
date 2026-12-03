## int16-sleepu: unattended sleep test, phone on the PC cable the whole time (2026-11-17)

Owner decision 2026-11-17: no attended sleep session; only the Power-key wake is left for daily use.
This replaces the attended `int14-sleep-rtc-deep-r6` session above. One boot proves:
- (a) s2idle entry and exit;
- (b) a deep sleep longer than 60 s with the CL0 watchdog kept armed (60 s), no watchdog reset,
  resumed in the same boot;
- (c) an S-RTC alarm wakes the phone from s2idle and from deep.

That decides S-RTC for the daily (owner gate).

**Do not run `int16-sleepu`** (recovery `b8be4471`, ramdisk build-47): it ends at Android's first
suspend attempt (the 2026-11-19 run: PID1's timer restarted the phone at 111 s with `reason=5 errno=4`,
an EINTR from the freezer; SLEEP_OK section above).

**Do not run `int16-sleepu-r2`** (recovery `c5b4c98c`, ramdisk build-54) either: it cannot suspend.
On its 2026-11-19 run the timer fix held (`reason=deadline`, `timer_eintr=4`), but all four suspend
attempts (114, 204, 295, 385 s) aborted while freezing user space: `suspend_success=0
suspend_fail=4 last_failed_errno=-16 last_failed_step=freeze`, because the firmware cache's Wi-Fi
requests fell back to a uevent (SLEEP_OK section above).

**Do not run `int16-sleepu-r3`** (recovery `14e90fe0`) any more either: it cannot suspend. On its
2026-11-19 run (04:01-04:09) the firmware fix held (PID1's `firmware_class.path := ... match`, no
fallback in the three suspend windows, freezing completed in 0.011-0.014 s), but all three attempts
failed in device suspend: the UFS read-only guard rejected sd's SYNCHRONIZE CACHE(10)
(`diagnostic rejects SCSI opcode 35` four times, `scsi_bus_suspend returns -5`,
`last_failed_dev=0:0:0:0`, errno -5, step suspend), and each time `PM: Pending Wakeup Sources:
NETLINK` appeared about 10 ms after dwc3's `crownlte system suspend entry` (cable in, gadget
configured).

**Do not run `int16-sleepu-r4`** (recovery `492003cf`) either: Sol 6.2 R1 on r4 found that the
suspend-abort text, which holds wakeup-source names (with the r4 trial names a task's comm), was used as
a format string, and asked for positive UFS evidence.

**Do not run `int16-sleepu-r5`** (recovery `bdc4477d`) either: Sol 6.2 R2 on r5 found that a relayed
user-space uevent could be shown as kernel-generated, and that two trial log sites printed
synchronously in atomic context.

**Do not run `int16-sleepu-r6`** (recovery `a12cdbc2`) either: Sol 6.2 R3 on r6 found that the
synchronous abort summary still flushed the deferred per-source lines with IRQs off.

**Do not run `int16-sleepu-r7`** (recovery `ac2c2295`) any more: its 2026-11-19 run was clean but
cannot suspend. All four attempts aborted about 9 ms after dwc3's `crownlte system suspend entry`:
- the gadget disconnect sent `change@/devices/virtual/android_usb/android0` (`USB_STATE=DISCONNECTED`)
  during the suspend;
- the health HAL (pid 318, `vendor.health-samsung`) took the wakeup:
  `NETLINK-15:android.hardwar:318/588`.

The S-RTC wake alarm was never armed either, as in every earlier sleepu run: `IRQ mask TOP[0x02] <= 0xff
failed (-5, read back 0x07)`.

**Do not run `int16-sleepu-r8`** (recovery `ee221982`) either: Sol 6.2 R1 on r8 asked for the USB
state reporting to track CONFIGURED -> CONNECTED, for trial markers that do not depend on shared log
limits, and for checked wakeup registration; and the daily now keeps 4.9's USB host-session hold.

**Do not run `int16-sleepu-r9`** (recovery `a526d618`) either: Sol 6.2 R2 on r9 found that its USB
verdict could PASS with a whole window lost in a capture gap or with a `yes` line whose entry frame was
lost (S6), and asked for daily fixes in the USB state reporting (S9, S10), the USB host-session hold
(S7, S8, S11; the owner then chose the design below) and the RTC wakeup unwind (S12), and for an RTC
alarm record tied to its suspend (S13).

**Do not run `int16-sleepu-r10`** (recovery `c6c4bc7c`) either: Sol 6.2 R3 on r10 found a
use-after-free in its USB state uevent retry (S14), host-session reads applied after newer host
activity (S15), and a USB verdict that a suspend count, a non-deadline restart or a bare pmsg could
turn into PASS (S16, S17).

**Do not run `int16-sleepu-r11`** (recovery `9dc20013`) either: Sol 6.2 R4 on r11 found that a slow
host whose BC_STATUS still reads a DCD timeout could lose the daily's host-session hold (S22), and
that the USB verdict could still PASS after a returned restart syscall, a restart return seen only in
the pmsg, or deadline markers in the wrong order (S24). Run `int16-sleepu-r12`.

**Pack:** `int16-sleepu-r12` (PC: `trial-romram-20261104\int16-sleepu-r12`, recovery.img `0d8e9b9d`,
68149248 bytes; on gekko `rom-ram/pack-romram-int16-sleepu-r12`). It is `int16-sleepu-r11` with only the
kernel Image replaced (DTB, ramdisk, shim and parent identical; checked by unpacking and by rebuilding
the shim, PROVENANCE.txt):
- kernel `crownlte-integration-16` `f37b69ccd`, Image `e402489f`: r11's kernel plus
  - `ee891de08`: a DCD-timeout BC_STATUS read (0x85) no longer ends a host session whose setups came on
    the same attachment (a slow host, 4.9 TIMEOUT_OPEN with enumeration); a power-only port still
    never holds. The trial still leaves the hold unregistered;
  - `37c1f0754`: the android_usb device is unregistered directly at gadget teardown (no lookup by
    device number);
  - `f37b69ccd`: the PMIC interrupt is quiesced while a new arm number is published, and each RTC alarm
    record says whether it ran after that suspend's noirq phase (`after its noirq suspend`) or
    before it (`before its noirq suspend: ambiguous`).
- r11's kernel (`3606b5f13`):
  - `c589153ca`: the USB state uevent work no longer retries a failed send (the retry could run on a
    freed gadget); the reported state still advances only on a successful send, and the next state
    change sends what is missing; the work is queued only while the device exists, and the teardown
    cancels it;
  - `d79490c37`: the host-session hold's BC_STATUS reads carry a generation, so a read started
    before a host control request never ends the session; a disconnect drops the cached read; a read
    the hold asks for runs at once; an SDP port with a DCD timeout (no data contact, 4.9
    TIMEOUT_OPEN) is not a host session; the MUIC publishes and tears down in order. The trial still
    leaves the hold unregistered;
  - `3606b5f13`: the RTC alarm record takes the arm number at handler entry, and a new arm waits
    for a handler still running (`synchronize_irq()`).
- r10's kernel (`10cc953f2`):
  - `8285a3a40`: the daily's USB host-session hold (wakeup source `max77705-usb-host`, 4.9's
    `dwc3-otg` wakelock) is now taken by real host activity (a control request from the host, with
    VBUS and no charger class in the last BC_STATUS read) and released by the gadget's disconnect or
    by the BC_STATUS poll (unplug, a charger class, 5 failed reads in a row, the poll switched off).
    In this trial `samsung,trial-deep-on-usb-host` still leaves it unregistered, so the phone sleeps
    on the PC cable;
  - `75067e5ae`: the android `configured` flag follows `cdev->config` (SET_CONFIGURATION 0 or a
    failed one is unconfigured); the USB state user space was told follows the last uevent actually
    sent (r10 also retried a failed send; r11 removes that);
  - `10cc953f2`: a failed RTC wakeup init fully disables the RTC alarm; the PMIC arm line is numbered,
    `crownlte trial: PMIC IRQ wake armed for this suspend #N (irq M, gpa0-1)`, and every RTC alarm 0
    interrupt logs `crownlte trial: RTC alarm 0 interrupt after PMIC wake arm #N (wake still
    armed|disarmed, after resume)`, not rate-limited (the window check ties it to its suspend by #N).
- r9's kernel (`1695000d0`):
  - `959724576`: the USB state uevent work also tracks the last reported CONFIGURED state (a
    re-enumeration that stops after GET_DESCRIPTOR now reports CONNECTED); trial line per uevent sent:
    `crownlte trial: android_usb uevent USB_STATE=... sent; during system suspend: yes|no`;
  - `8b6681455`: the first form of the USB host-session hold (BC_STATUS poll only; r10 replaces
    how it is taken). `samsung,trial-deep-on-usb-host` turns it off;
  - `1695000d0`: wakeup registration checked; the PMIC arm trial line (numbered in r10).
- r8's kernel:
  - `7e83376e4`: the android USB state uevent work runs on the freezable workqueue, so a
    disconnect during a suspend is reported after the thaw (as the state is then), not in the
    middle of the suspend;
  - `4b3f5832a`: the S2MPS18 interrupt-mask read-back compares only the bits the chip implements
    (INTSRC_MASK 0x07, INT6M 0x7f, others 0xff); the writes and the ACPM write policy are unchanged;
    the PMIC interrupt (gpa0-1) gets armed and the RTC alarm IRQ wired;
  - `11b34e838`: at its first step the trial plan logs whether the wake alarm RTC is present.
- r7's kernel: `84cdfb40d` (the abort summary deferred on the trial path) and:
  - `076213954`: a uevent's `action@devpath` is shown only when `alloc_uevent_skb()` marked it
    kernel-generated (the privileged uevent relay sends user payloads with portid 0 too);
  - `aa2928092`: the per-source abort lines and the first-read line use `printk_deferred`; the first
    read must have transferred data and reports `<done> of <bufflen> bytes`; the trial static key
    guards the completion path; `%` is filtered from dentry-derived names too.
- r5's kernel changes, still in:
  - `246f3245e`: the abort text is logged with `"%s"`; at an abort the trial diagnostic also prints
    every active wakeup source on its own line (`PM: crownlte trial: pending wakeup source: ...`);
  - `ff8c163fa`: the trial netlink log checks its rate limit first, shows a uevent's `action@devpath`
    only for kernel uevents, reads the interface name from the message itself;
  - `007758178`: trial lines `crownlte: UFS W-LU system suspend ...`, `... system resume ...` and
    `crownlte: UFS first read after system resume ...` for the UFS verdict below.
- r4's kernel changes, still in:
  - `970a82adb`: the UFS read-only guard completes SYNCHRONIZE CACHE(10) 0x35 and (16) 0x91, in exactly
    sd's form (all bytes after the opcode 0, no data), locally with GOOD; they are never sent. Nothing
    else in the guard changed;
  - `0e751c999`: TEST-ONLY diagnostic (CONFIG_CROWNLTE_TRIAL_WAKEUP_NAMES; acts only with the DT
    property below): epoll wakeup sources are named after the task that registered them, and netlink
    deliveries during a suspend's device phases are logged. The NETLINK source is **not** silenced:
    r4 is the run that names it;
- DTB `romram-v23a-int16-sleepu` `09d59e45` (r4's) = r3's `5d2f63d9` plus one TEST-ONLY property,
  `/chosen crownlte,trial-wakeup-names`: the int14 r6 rtc-deep trial (S-RTC open for testing, deep the
  default mem_sleep, G-CHG-RESTART open), the three TEST-ONLY sleep switches and the firmware bootargs
  (integration-16.md sections 9-11);
- ramdisk **build-60** `2ff23fe1` (as r3).

**New since r4, never run on hardware:** with the SYNCHRONIZE CACHE completed, a suspend now goes on to
the UFS device suspend (SSU POWERDOWN, link off, PHY isolation) and, at resume, a full UFS reset and
init (spm_lvl 5, as 4.9). If UFS does not come back, Android's SYSTEM/VENDOR reads fail (it runs from
UFS, read-only): expect a crash or a hang until PID1's deadline restart. Report it (UFS verdict below).

**If the phone hangs (r4-r12):** if `run-trial.sh` stops with `PHONE DID NOT RETURN` and the phone is
still hung (no screen, no adb, no restart), hold **Power + Volume Down** for about 10 s until it
restarts; let it boot Lineage (4.9, BOOT); then restore by hand as at the end of `run-trial.sh`:
`bright-recovery.img` to RECOVERY, and check the RECOVERY sha256 reads
`8763860c11a272cb6c341f2fc561e38adb5ea621a16ef7a5b083d9b6d28a8a0e`. Keep `serial-ready.bin` (and
`first-return-pmsg.bin` if it was read) and report. If it loops into RECOVERY, use Odin with
`bright-recovery.tar`.

**What runs by itself:**
- the PC helper turns the screen off after `sys.boot_completed`, then disconnects adb;
- Android suspends;
- the kernel's trial plan runs **step 1**: s2idle with an S-RTC alarm at 45 s;
- Android suspends again; **step 2**: deep with an S-RTC alarm at 120 s, twice the watchdog's 60 s;
- Android suspends a third time (deep): PID1's deadline alarm at 420 s wakes the phone, and PID1
  restarts it into Lineage.

While the phone sleeps:
- **The USB link drops:** the PC sounds a disconnect, and a connect after each wake. That is
  expected. `romram-capture.ps1` reopens the COM port by itself.
- **Charging stops** about 80 s into the deep sleep (the charger watchdog), and G-CHG-RESTART
  restarts it at the first poll after the wake.

### Exact PC steps
1. Phone in Lineage, on the PC USB port (the usual `adb devices` entry), screen unlocked or locked,
   either is fine.
2. Git Bash:
   `RETURN_SECS=600 bash /c/Users/Patrick/tools/run-trial.sh /c/Users/Patrick/tools/trial-romram-20261104/int16-sleepu-r12 470 /c/Users/Patrick/tools/trial-romram-20261104/romram-capture.ps1`
   - 470 s of capture covers the 420 s deadline plus the boot.
   - Each attempt is judged only on its own files (Sol sleepu-r2 R1 S1): `romram-capture.ps1`
     appends to `serial-ready.bin`, so `run-trial.sh` (2026-11-19) first moves any earlier
     attempt's `serial-ready.bin`, `first-return-pmsg.bin`, `reset-reason.txt`, `capture.log`,
     `done.flag` and `helper.out` into `attempt-<date-time>/` in the pack dir, and says so in its
     log. Judge only the files at the top of the pack dir, and only if this attempt's own harness
     log (`run.log`, written fresh with `>`) shows startup got past the archiving: it must contain
     the `push` line (Sol sleepu-r2 R2 S1). If archiving fails, `run-trial.sh` exits before any phone
     action and the pack-root files are the old ones: do not judge them. If `run-trial.sh` stops
     with `PHONE DID NOT RETURN`, the pmsg and reset-reason files of that attempt are missing, not
     stale. Run attempts one at a time, never two `run-trial.sh` at once.
   - `RETURN_SECS=600` gives the restarted phone 10 min to come back.
3. As soon as it logs `capture 470s + reboot recovery`, start in a second window (PowerShell):
   `powershell -ExecutionPolicy Bypass -File C:\Users\Patrick\tools\trial-romram-20261104\romram-sleepu.ps1`
   It:
   - waits up to 420 s for adb over NCM, then for `sys.boot_completed=1`, then 5 s;
   - as the **non-root adb shell**, sets `stay_on_while_plugged_in` to 0 if it is on (RAM /data);
   - sends `input keyevent 223` (KEYCODE_SLEEP: screen off, never on), and only if Android is
     still Awake, `input keyevent 26` once;
   - logs `mWakefulness`, the sleep platform status and the wake locks;
   - runs `adb disconnect`.

   It must end with `PASS screen off (mWakefulness=Asleep)` (or `=Dozing`). Its log is
   `trial-romram-20261104\sleepu-<date>.log`.
4. Do not touch the phone or the cable until `run-trial.sh` prints `RECOVERY restored`, about
   8-10 min after step 2.
5. Keep from the trial dir:
   - `serial-ready.bin` (capture);
   - `first-return-pmsg.bin` (the trial's last ~16 KB of console, read back on Lineage);
   - `reset-reason.txt`;
   - `capture.log`;
   - the helper log.

If the helper fails (no adb, screen still on): the plan still starts when the screen times out by
itself. Leave the run alone and report the helper log with the result.

### Greps (Git Bash, in the trial dir)
- Identification (serial):
  `grep -a "TRIAL ONLY" serial-ready.bin`
  - the boot lines: `trial-deep-on-usb-host`, `trial-sleep-plan): 2 steps: s2idle 45 s, then deep
    120 s; default mem_sleep deep; wake alarm RTC ...`, `trial-suspend-on-charger`. The plan's boot
    line is printed before the RTC registers, so it says `NOT present yet` even when all is well;
  - (r8) at the first plan step: `trial-sleep-plan): trial plan: wake alarm RTC present (step 1)`.
    `... NOT present (step N): the step alarm cannot wake the system` means the S-RTC is not usable
    (see the PMIC item below): the plan alarm then cannot wake the phone. Report it together with the
    actual attempt lines (`trial plan: step N/2 attempt K: ...`), whatever they say (r7, with no wake
    RTC: s2idle attempts `RETRY: woken-before-the-alarm` with 0 ms suspended, the deep attempt
    `aborted+1`).
  - (r9-r12) `TRIAL ONLY (samsung,trial-deep-on-usb-host): no USB host-session wakeup hold (4.9
    dwc3-otg); the system may sleep with a USB host attached` (from the MUIC), and **no**
    `wakeup source max77705-usb-host held` line: `grep -a "max77705-usb-host" serial-ready.bin`. A
    `held` line means the trial switch did not reach the MUIC and the hold keeps the phone awake
    while the PC is attached (since r10 it would be taken at the PC's first control request): report it
    (the plan then shows no sleep).
- **PMIC interrupt armed (r8, S-RTC):** all of
  `grep -a -E "PMIC IRQ armed on irq|PMIC IRQ not armed|IRQ mask (TOP|PMIC)\[|alarm IRQ NOT wired|wake alarms through the PMIC interrupt|wake enabled for irq [0-9]+ \(gpa0-1\)|PMIC interrupt:" serial-ready.bin`
  - `s2mps18-acpm s2mps18-pmic: PMIC IRQ armed on irq N (gpa0-1, wake-capable): INT2M 0xfb (RTCA0
    only), INTSRC_MASK 0xfe (PMIC source), others 0xff`, and no `IRQ mask ...[...] failed` and no
    `PMIC IRQ not armed`;
  - `s2mps18-acpm-rtc ...: rtc0: read_time + alarm 0 (no set_time), wake alarms through the PMIC
    interrupt (OWNER GATE S-RTC)` (not `alarm IRQ NOT wired`);
  - per suspend window (the window check below): `PMIC wake arm: #N` (r10 trial line `crownlte trial:
    PMIC IRQ wake armed for this suspend #N`, printed by the PMIC's own suspend callback after
    `enable_irq_wake()` worked; N counts the arms since boot; the pinctrl `wake enabled for irq N
    (gpa0-1)` line is only a hint, it drops to debug after 32 records). A window that aborted before
    the device suspend reached the PMIC has no such line;
  - when the alarm wakes a window: `RTC wake: corroborated (arm #N, ...)` from the window check, that
    is, the attempt's plan line says `wake irq N s2mps18-irq` **and** a `crownlte trial: RTC alarm 0
    interrupt after PMIC wake arm #N` record carries that window's arm number (Sol R2 S13: the record
    comes from the PMIC's IRQ thread, which can run after `PM: suspend exit`, so it is tied to its
    suspend by #N, not by where it lands; `wake still armed` means the thread ran before the PMIC's
    resume callback, `disarmed, after resume` after it). r11 (Sol R3 S18): the thread takes the arm
    number and that state when it starts, a new arm waits for a running thread, and the check rejects
    a record that appears after a later arm line. r12 (S23): the record ends with `after its noirq
    suspend` (the handler ran after that suspend's noirq phase: the wake interrupt) or `before its
    noirq suspend: ambiguous` (an interrupt already pending at the arm, or one during the suspend
    entry); only the first corroborates. The rate-limited `PMIC interrupt: ... (RTC alarm 0)` line is
    only a hint now.
  A failure here is a finding (report the lines); the sleep verdict's alarm items then cannot PASS.
- **Per-window markers (r12): USB state uevent during a suspend, PMIC wake arm, RTC alarm (Sol 6.2
  R2 S6, S13; R3 S16-S18; R4 S23, S24).** Run in the trial dir: it reads `serial-ready.bin` and
  `first-return-pmsg.bin`; the window part uses the same deduplicated kernel-frame stream as the UFS
  check.
  ```
  M='crownlte trial: android_usb uevent .*during system suspend: yes'
  SY=$(grep -a -c "$M" serial-ready.bin); PY=$(grep -a -c "$M" first-return-pmsg.bin 2>/dev/null)
  grep -a "$M" serial-ready.bin first-return-pmsg.bin 2>/dev/null | cut -c1-240
  ND=$(grep -a -H -E 'crownlte-diag: sleep_ok evidence: |crownlte-diag: independent timer event=2 reason=' serial-ready.bin first-return-pmsg.bin 2>/dev/null | grep -a -v -E ' reason=deadline([^a-z_-]|$)|event=2 reason=1 ')
  RR=$(grep -a -H -E 'independent timer restart returned|independent restart syscall returned|independent timer event=3 |independent timer child reaped|independent timer child cannot be waited for' serial-ready.bin first-return-pmsg.bin 2>/dev/null)
  printf '%s\n' "$ND" | sed '/^$/d; s/^/NOT THE DEADLINE: /' | cut -c1-240
  printf '%s\n' "$RR" | sed '/^$/d; s/^/RESTART RETURNED: /' | cut -c1-240
  NDN=$(printf '%s' "$ND" | grep -c .); RRN=$(printf '%s' "$RR" | grep -c .)
  grep -a -E '^[0-9]+,[0-9]+,[0-9]+,[^;]*;' serial-ready.bin | sort -t, -k2,2n -u | awk -F, -v sy="${SY:-0}" -v py="${PY:-0}" -v nd="${NDN:-0}" -v rr="${RRN:-0}" '
    function num(p, key,   v) { v = p; if (!sub(".*" key, "", v)) return -1; sub(/[^0-9].*/, "", v); return v == "" ? -1 : v + 0 }
    BEGIN { prev = -1 }
    { seq = $2 + 0; miss = seq - prev - 1; prev = seq; p = substr($0, index($0, ";") + 1) }
    miss > 0 && inw { gap[w] = 1 }
    miss >= 3 && !inw { if (init) { og++; print "GAP of " miss " records outside the windows, before: " substr($0, 1, 160) } else pre++ }
    p ~ /^Run .* as init process/ { init = 1 }
    p ~ /^PM: suspend entry/ { if (inw) unp[w] = 1; w++; inw = 1; lastent = NR; if (!ev) ent++ }
    p ~ /^crownlte trial: android_usb uevent / { marks++; if (p ~ /during system suspend: yes/) { if (inw) yw[w]++; print (inw ? "w" w : "outside every window:") " USB STATE UEVENT DURING SUSPEND: " substr($0, 1, 200) } }
    inw && p ~ /crownlte trial: PMIC IRQ wake armed for this suspend #[0-9]/ { k = num(p, "for this suspend #"); arm[w] = k; armw[k] = w }
    p ~ /crownlte trial: PMIC IRQ wake armed for this suspend #[0-9]/ { k = num(p, "for this suspend #"); if (k > maxarm) maxarm = k }
    p ~ /crownlte trial: RTC alarm 0 interrupt after PMIC wake arm #[0-9]/ { k = num(p, "after PMIC wake arm #"); a = p !~ /after its noirq suspend/; if (k < maxarm) { if (!(k in cross)) cross[k] = maxarm } else if (!(k in how) || (amb[k] && !a)) { if (!(k in how)) recs[++nr] = k; how[k] = p ~ /wake still armed/ ? "still armed" : "after resume"; amb[k] = a } }
    inw && p ~ /trial plan: step [0-9]+\/[0-9]+ attempt [0-9]+:/ { plan[w] = p; s2[w] = (p ~ / wake irq [0-9]+ s2mps18-irq /) }
    !ev && p ~ /^crownlte-diag: sleep_ok evidence 2: / { a = num(p, " suspend_success="); b = num(p, " suspend_fail="); if (a >= 0 && b >= 0) { ev = 1; tot = a + b } }
    p ~ /^crownlte-diag: sleep_ok evidence: .* reason=deadline( |$)/ { dl1 = NR }
    p ~ /^crownlte-diag: diagnostic deadline reached/ { dlr = NR }
    p ~ /^PM: suspend exit/ { if (inw) closed[w] = 1; else { orphan++; print "EXIT WITHOUT AN ENTRY: " substr($0, 1, 160) } inw = 0 }
    END {
      tail = dl1 > lastent && dlr > dl1 && !nd && !rr
      for (i = 1; i <= w; i++) {
        r = ""
        if (gap[i]) r = r "; sequence gap in the window"
        if (unp[i]) r = r "; exit missing before the next entry"
        if (!closed[i] && !unp[i] && !tail) r = r "; exit missing and no deadline restart after its entry"
        u = yw[i] ? "FAIL" : r != "" ? "INCONCLUSIVE (" substr(r, 3) ")" : closed[i] ? "PASS" : "PASS (cut by the deadline restart; serial gap-free from its entry through the restart lines)"
        if (u == "FAIL") nf++; else if (u !~ /^PASS/) ni++
        k = arm[i]
        if (s2[i]) rw = (k && (k in how) && !amb[k]) ? "corroborated (arm #" k ", " how[k] ")" : "INCONCLUSIVE (" (!k ? "no PMIC wake arm line in this window" : (k in how) ? "the RTC alarm record for arm #" k " ran before that suspend reached its noirq phase" : (k in cross) ? "the RTC alarm record for arm #" k " comes after arm #" cross[k] : "no RTC alarm record for arm #" k) ")"
        else rw = plan[i] == "" ? "- (no plan line)" : "- (not an s2mps18-irq wake)"
        printf "window %d: USB state uevent during suspend: %s; PMIC wake arm: %s; RTC alarm record: %s; RTC wake: %s\n", i, u, k ? "#" k : "none", k && (k in how) ? "#" k " " how[k] (amb[k] ? ", ambiguous" : "") : "none", rw
        if (plan[i] != "") print "  " substr(plan[i], 1, 240)
      }
      for (j = 1; j <= nr; j++) if (!(recs[j] in armw)) print "RTC alarm record for arm #" recs[j] " (" how[recs[j]] "): no window shows that arm line"
      for (k in cross) print "RTC alarm record for arm #" k " after arm #" cross[k] ": rejected (crosses a later arm)"
      why = ""
      if (!marks) why = why "; no android_usb marker line in the whole capture"
      if (orphan) why = why "; " orphan " exit line(s) without an entry"
      if (og) why = why "; " og " gap(s) of 3+ records outside the windows after init"
      if (!init && pre) why = why "; no init line and " pre " gap(s) of 3+ records"
      if (w && !tail) why = why "; no deadline restart after the last entry (framed serial: evidence line 1 reason=deadline, then diagnostic deadline reached; neither capture with another reason or a restart return)"
      if (ni) why = why "; " ni " window(s) INCONCLUSIVE"
      if (!w) why = why "; no window"
      printf "diagnostic only: suspend_stats %s, entries before PID1 evidence line 2: %d; yes lines: serial %d, pmsg %d\n", ev ? tot " suspends" : "not printed", ent, sy, py
      printf "USB state uevent verdict: %s (windows %d, android_usb marker lines %d)\n", (sy || py || nf) ? "FAIL" : why != "" ? "INCONCLUSIVE (" substr(why, 3) ")" : "PASS", w, marks + 0
    }'
  ```
  - **USB state uevent verdict.** The trial line `crownlte trial: android_usb uevent USB_STATE=...
    sent; during system suspend: yes|no` (r9) is printed for every USB state uevent sent, not behind
    a shared log limit. `yes` means `pm_suspend_target_state` was set, which the kernel does only
    between `PM: suspend entry` and `PM: suspend exit`.
    - **FAIL** if any `during system suspend: yes` line appears anywhere: in a window, outside every
      window (its entry frame lost), as a logcat copy, or in `first-return-pmsg.bin`. All such lines
      are printed first.
    - **PASS** only with all of:
      - no `yes` line, and at least one marker line (the boot's `USB_STATE=CONFIGURED ... during
        system suspend: no` is expected);
      - every window closed by its own exit, with no sequence gap inside it, and no exit line
        without an entry;
      - no gap of 3 or more records outside the windows after the kernel's `Run /init as init
        process` (3 = entry, `yes` line, exit: the smallest window that could hide a FAIL; before
        init there is no user space and no suspend; with no init line in the capture, every such
        gap counts), whatever the suspend count says (r11, S16; the count from PID1's evidence
        line 2 is printed as a diagnostic only);
      - the deadline restart after the last entry, in the framed serial (kernel frames, not logcat
        copies or the pmsg): evidence line 1 with `reason=deadline`, and after it (r12, S24)
        `crownlte-diag: diagnostic deadline reached`;
      - nothing against it in either capture (r12, S24: `serial-ready.bin` and
        `first-return-pmsg.bin`, any form): no evidence line 1 with another reason and no
        `independent timer event=2` with a reason other than 1 (printed as `NOT THE DEADLINE:
        <file>:<line>`), and no restart return: the timer child's `independent timer restart
        returned`, or PID1's `independent timer event=3` / `independent restart syscall returned`,
        or (Sol R5 S26) PID1's `independent timer child reaped` / `independent timer child cannot be
        waited for`: the child exits only after `reboot()` returned (`init.c:780`, `:872`), so its
        reap proves the restart failed even when the three return records were lost in a gap
        (printed as `RESTART RETURNED: <file>:<line>`). A sleep-error restart is not a PASS here (the
        sleep verdict FAILs it);
      - the last window may be open (cut by the restart) only when that deadline restart follows
        its entry and the framed serial has no gap from its entry through it: PID1 prints those
        lines after the thaw, when `pm_suspend_target_state` is already back to on, and the reboot
        then blocks any further suspend, so nothing after them can say `yes`. `first-return-pmsg.bin`
        alone never proves the tail; it is only searched for `yes` lines, other reasons and restart
        returns.
    - **INCONCLUSIVE** otherwise; the reasons are on the verdict line and the window lines.
  - **RTC wake** per window: `corroborated (arm #N, still armed|after resume)` when the attempt's plan
    line says `wake irq N s2mps18-irq` and an RTC alarm record with that window's arm number exists,
    was logged before any later arm line, and ran after that suspend's noirq phase (r12, S23: `after
    its noirq suspend`; a later such record replaces an ambiguous one). Otherwise, with that plan
    line, `INCONCLUSIVE (...)` with the reason: no record for arm #N, a record that comes after arm
    #M (S18), a record that ran before the noirq phase (S23: `, ambiguous` on the record), or no PMIC
    wake arm line in the window. The step's `wake irq s2mps18-irq` is then not shown to be the RTC
    alarm, and the sleep verdict cannot PASS on that step (Verdicts). `RTC alarm record for arm #N
    ...: no window shows that arm line` (for example `#0`, an alarm before the first suspend) is
    information.
  - **Checked (2026-11-19, this exact command):**
    - `int16-sleepu-r7` -> `INCONCLUSIVE (no android_usb marker line in the whole capture; 1 exit
      line(s) without an entry; 2 gap(s) of 3+ records outside the windows after init)`;
      `int16-sleepu-r3` -> windows 1 and 3 PASS, window 2 `INCONCLUSIVE (sequence gap in the
      window)`, verdict INCONCLUSIVE (no marker lines; the 9-record gap 1785 -> 1795 after init).
      Both end with the deadline restart in order, with no other reason and no restart return in
      either capture;
    - 46 synthetic logs as expected (int16-tools/synth12b.py; each of 22 rule mutants fails at least
      one, int16-tools/wmut12b.py). Sol R5 (S26): both deadline markers and PID1's `independent
      timer child reaped status=0` with the return records lost in a 1-record and in a 2-record gap:
      the check before S26 `PASS`, this one `INCONCLUSIVE` (`RESTART RETURNED`); also the ECHILD
      form only in the pmsg. Earlier cases, replayed with the r11 check and this one:
      - R4 (S24): both deadline markers followed by PID1's `independent timer event=3` and
        `independent restart syscall returned`: r11 `PASS`, r12 `INCONCLUSIVE` with `RESTART
        RETURNED`; the timer child's `restart returned` only in `first-return-pmsg.bin`: r11
        `PASS`, r12 `INCONCLUSIVE`; the two deadline markers reversed: r11 `PASS`, r12
        `INCONCLUSIVE`;
      - R3 traces 1-3 (a gap after an exit with a matching count; a sleep-error restart; an open
        final window with only a watchdog line and a pmsg) and the R2 cases: INCONCLUSIVE (R2 `yes`
        with its entry lost: FAIL) with both checks;
    - also: a sleep-error line 1 only in the pmsg, the deadline evidence only as unframed copies
      (both INCONCLUSIVE); an alarm record only before the noirq phase (RTC wake INCONCLUSIVE) and
      an ambiguous record followed by the wake record (corroborated); and the r11 set (gaps, cut
      windows, restart forms, RTC records, continuation records, unanchored text).
  The RTM_NEWLINK lines for `crownadb0` (carrier lost when the NCM function disconnects) in the netlink
  log are expected and held no wakeup in r7.
- The plan (serial; the summary is also repeated near the end of the pmsg):
  `grep -a "trial plan:" serial-ready.bin; grep -a "trial plan: done" first-return-pmsg.bin | tail -1`
- PID1's deadline cycle (the third sleep: deep, the deadline alarm):
  `grep -a "sleep_ok evidence" first-return-pmsg.bin`
  - line 2's `timer_eintr=` counts interrupted timer waits: usually about one per suspend attempt
    (aborted ones and Android retries add more; a freeze that finds the timer child outside its wait
    adds none, so a low count is not a finding). Information only.
- The build-47 failure must be gone: line 1 reads `reason=deadline` (enough to identify the
  restart cause; the third sleep's own verdict is still line 1's `verdict=`), and
  `grep -a "independent timer event=2" serial-ready.bin first-return-pmsg.bin` shows only
  `reason=1` (the deadline), never `reason=5` (sleep error). PID1 may not get to print that numeric
  event before the restart: if it is absent, `reason=deadline` on line 1 identifies the restart
  cause.
- Mode, watchdog, charger:
  `grep -aE "PM: suspend (entry|exit)|deep request:|kept armed|resume: armed|resume: found WTCON|deep cycle:|CPU_SUSPEND|G-CHG-RESTART|charger wdt kick" serial-ready.bin`
- Reset cause: `cat reset-reason.txt`.
- **UFS verdict (r7, simplified), stated separately from the sleep verdict.** One kernel-frame
  stream (no logcat `L;` copies), deduplicated by sequence number and in sequence order; the filter
  keeps continuation (`c`) records, so it never makes a sequence gap itself. Window boundaries match
  only at the start of the record text (`PM: suspend entry`, `PM: suspend exit`). `PM: suspend exit`
  is printed after the resume callbacks, so the W-LU suspend and resume lines and the UFS re-init lines
  belong inside the window; the first read may come before or after the exit.
  ```
  grep -a -E '^[0-9]+,[0-9]+,[0-9]+,[^;]*;' serial-ready.bin | sort -t, -k2,2n -u | awk -F, '
    function ufs(l) { return l ~ /11120000\.ufs|[ []0:0:0:[0-9]|dev sd[a-z]|\[sd[a-z]\]|\(sd[a-z][0-9]*\)/ && l !~ /by-name\// }
    function bad(l) { return l ~ /fail|FAIL|timeout|rejects|returns -|Sense Key|I\/O error|EXT4-fs error|error -[0-9]|err=-|Error / && l !~ /errors PA=|CAL errors 0/ }
    function restart(p) { return p ~ /^crownlte-diag: (sleep_ok evidence: |independent timer event=2 |diagnostic deadline reached)/ || p ~ /restart: armed for [0-9]+ s and no longer petted/ }
    { seq = $2 + 0; g = (prev && seq != prev + 1); prev = seq; p = substr($0, index($0, ";") + 1) }
    g && inw { gap[w] = 1 }
    g && !inw && pend { gap[pend] = 1 }
    p ~ /^PM: suspend entry/ { pend = 0; w++; inw = 1 }
    inw && p ~ /diagnostic completes SCSI opcode/ { loc[w]++ }
    inw && ufs($0) && bad($0) && !(p ~ /diagnostic rejects SCSI opcode/ && p !~ /opcode (35|91)( |$)/) { fail[w]++; print "w" w " UFS FAILURE: " $0; next }
    inw && ufs($0) && bad($0) { look[w] = look[w] "\nw" w " look (UFS line in the window): " $0 }
    !inw && w && ufs($0) && bad($0) { look[w] = look[w] "\nw" w " look (UFS line after the exit): " $0 }
    inw && p ~ /crownlte: UFS W-LU system suspend/ { sus[w] = (p ~ /suspend done: ret 0, dev pwr mode 3, link state 0/) ? "ok" : (p ~ /skipped/ ? "skip" : "bad"); print "w" w " " $0 }
    inw && p ~ /crownlte: UFS W-LU system resume/ { res[w] = (p ~ /resume done: ret 0, dev pwr mode 1, link state 1/) ? "ok" : (p ~ /skipped/ ? "skip" : "bad"); if (res[w] == "ok") pend = w; print "w" w " " $0 }
    p ~ /crownlte: UFS first read after system resume/ { if (pend) { rd[pend] = 1; print "w" pend " " $0; pend = 0 } }
    w && restart(p) { rst[w] = 1 }
    w && p ~ /^crownlte-diag: independent timer restart returned/ { rst[w] = 0 }
    p ~ /^PM: suspend exit/ { if (inw) closed[w] = 1; inw = 0 }
    END {
      for (i = 1; i <= w; i++) {
        r = ""
        if (!closed[i]) r = r "; exit missing" (i == w ? ", no restart evidence" : "")
        if (gap[i]) r = r "; sequence gap between the entry and the read"
        if (sus[i] == "skip" || res[i] == "skip") r = r "; W-LU runtime-suspended"
        if (sus[i] == "ok" && res[i] == "") r = r "; no W-LU resume line"
        if (res[i] == "ok" && !rd[i]) r = r "; no first-read GOOD before the next entry"
        if (look[i] != "") r = r "; UFS lines to look at (listed above)"
        if (fail[i] || sus[i] == "bad" || res[i] == "bad") v = "FAIL"
        else if (!closed[i] && i == w && rst[i]) v = "ended by the deadline restart (not judged)"
        else if (sus[i] == "" && r == "") v = "not reached (no UFS W-LU suspend in this attempt)"
        else if (sus[i] == "") v ="INCONCLUSIVE (no W-LU suspend line" r ")"
        else if (r != "") v = "INCONCLUSIVE (" substr(r, 3) ")"
        else v = "PASS"
        if (look[i] != "") print substr(look[i], 2)
        printf "UFS window %d: %s (W-LU suspend %s, resume %s, read %s, local SYNC CACHE lines %d)\n", i, v, sus[i] ? sus[i] : "-", res[i] ? res[i] : "-", rd[i] ? "yes" : "no", loc[i] + 0
        if (v == "FAIL") nf++; else if (v == "PASS") np++; else if (v ~ /^INCONCLUSIVE/) ni++
      }
      printf "UFS verdict: %s (windows %d: PASS %d, FAIL %d, INCONCLUSIVE %d)\n", nf ? "FAIL" : (np && !ni ? "PASS" : "INCONCLUSIVE"), w, np + 0, nf + 0, ni + 0
    }'
  ```
  The rules are deliberately simple (Sol 6.2 R3, S16/S17): the check only decides what it saw
  directly; everything else goes to a human.
  - **FAIL** only on a failure seen directly inside a window (entry to exit): a W-LU suspend or resume
    line that says `FAILED` or a wrong state, the sd suspend errors (`scsi_bus_suspend returns -N`,
    `failed to suspend async`, `Synchronize Cache(10) failed`, `Sense Key`), a guard reject of a
    SYNCHRONIZE CACHE (`diagnostic rejects SCSI opcode 35` or `91`), or another UFS host or UFS SCSI
    device error line (`11120000.ufs`, `0:0:0:<n>`, `[sdX]`, `dev sdX`, `(sdX..)`; not the modem's
    `/dev/block/.../by-name/` paths) inside the span. Each such line is printed as `wN UFS FAILURE:`.
  - **PASS** only with `UFS W-LU system suspend done: ret 0, dev pwr mode 3, link state 0` and
    `UFS W-LU system resume done: ret 0, dev pwr mode 1, link state 1` inside the window, the line
    `UFS first read after system resume: ... GOOD` before the next `PM: suspend entry`, no sequence gap
    from the entry to that read, and nothing in the "look" list for that window.
  - **INCONCLUSIVE** for everything else, with the reasons on the window line: no read seen, any gap,
    a missing resume line, a missing exit, and any UFS error line after the exit (until the next entry)
    or a guard reject of another opcode inside the window. Those lines are printed as `wN look (...)`
    for a human to judge; they never decide FAIL. No inference is drawn from errors after the exit.
  - **not reached:** a closed window with no W-LU suspend line, no gap and nothing to look at (the
    attempt stopped before UFS suspended).
  - **The last window** without its exit is `ended by the deadline restart (not judged)` only if a
    restart line follows its entry (`crownlte-diag: sleep_ok evidence: `, `crownlte-diag: independent
    timer event=2 `, `crownlte-diag: diagnostic deadline reached`, or the watchdog's `restart: armed
    for N s and no longer petted`) and no later `crownlte-diag: independent timer restart returned`
    line says the restart did not happen (S18); otherwise it is INCONCLUSIVE. A failure line inside it
    still makes it FAIL.
  - **Overall:** `UFS verdict: FAIL` if any window FAILs; `PASS` if at least one window PASSes and
    none is INCONCLUSIVE; otherwise `INCONCLUSIVE`.
  - `local SYNC CACHE lines` is information only (the guard's counter is global and rate-limited; it
    identifies neither the attempt nor the LUN).
  - **Checked (2026-11-19, this exact command):** `int16-sleepu-r3` -> windows 1-3 `FAIL`,
    `UFS verdict: FAIL`; `int16-sleepu-r2` -> windows 1-3 `not reached`, window 4 `INCONCLUSIVE`
    with the restart-time `diagnostic rejects SCSI opcode 35` and `Synchronize Cache(10) failed` lines
    after its exit listed (sd shutdown at the 422 s restart, before the r4 guard fix), `UFS verdict:
    INCONCLUSIVE`; 18 synthetic logs as expected (PASS; gaps inside the window and between the exit
    and the read; missing read; final exit missing with and without restart evidence, with a gap, and
    with `restart returned`; continuation records; unanchored text; errors after the exit before and
    after the read; a failed resume; a SYNC CACHE reject with the sd suspend error; another guard
    reject in the window; not reached).
  - Report the whole output, the `look` lines included, with the result.
- **Wakeup source names (r4-r12 diagnostic; information for the next step, no verdict):** same frame
  filter (`grep -a -E '^[0-9]+,[0-9]+,[0-9]+,[^;]*;' serial-ready.bin | sort -t, -k2,2n -u | ...`):
  - on: `grep -a "crownlte trial: epoll wakeup sources named"` (one boot line);
  - every abort: `grep -a -E "Pending Wakeup Sources:|Last active Wakeup Source:|Abort:|crownlte trial: pending wakeup source:"`.
    The `Pending Wakeup Sources:` summary is cut at 256 bytes, so with long names it can be
    truncated and hide a source; the `crownlte trial: pending wakeup source: <name> (event_count N
    active_count M)` lines list the active sources (up to 32) in full. They are a snapshot, taken only
    for counter-triggered aborts (when `pm_wakeup_pending()` finds the wakeup counters changed): an
    abort through `pm_abort_suspend` alone (`pm_system_wakeup()`) has no such lines (r7: the summary
    line itself is deferred on the trial path, same text), and a source can
    relax between the abort decision and the scan, so a source may be missing from them and `none
    active (an event was counted)` can appear.
    Names read `<name>[-<netlink protocol>]:<comm>:<tgid>[/<global tgid>]`, e.g.
    `NETLINK-15:healthd:412/1735` (protocol 15 = NETLINK_KOBJECT_UEVENT, uevents; 0 = NETLINK_ROUTE,
    link and address changes), or `eventpoll:<comm>:<tgid>` for an epoll set's own source. The tgid
    is the one the process sees (logcat and Android init use it); `/<n>` is the global one;
  - the netlink deliveries while devices suspend: `grep -a "crownlte trial: netlink during suspend"`.
    Each line has the receiving protocol and portid, the sender portid, the group, and for a uevent
    the kernel marked as its own (`(kernel uevent)`, set in `alloc_uevent_skb()`) its
    `action@devpath`; any other uevent, the relay's user payloads (portid 0 too) included, shows
    `uevent not marked kernel-generated (relay or user space), N bytes`; else
    the nlmsg type (RTM_NEWLINK 16 / RTM_DELLINK 17 also with ifindex, the interface name from the
    message, e.g. `crownadb0`, flags and change). At most 32 lines per 5 s;
  - report all of them with the result. If the sleep steps now PASS, NETLINK did not abort on its own.
- **The firmware fix held (r3, checked again in r4-r12)**, all of (r6: the kernel-frame filter in
  these commands keeps continuation records, `[^;]*;` instead of `-;`, so it makes no gap itself; on
  the r3 log the old filter reported `GAP` in windows 1-3, the new one only in window 2, a real gap,
  sequence 10318 -> 10328):
  - PID1 set the path: `grep -a "firmware_class.path :=" serial-ready.bin` shows
    `firmware_class.path := /vendor/firmware,/proc/<pid>/root/vendor/firmware errno=0; reads
    /vendor/firmware,/proc/<pid>/root/vendor/firmware: match` (the same pid twice);
  - no firmware fallback while Android is suspending (Sol sleepu-r3 R1 S2). Kernel frames only
    (logcat `L;` copies of kernel lines arrive late and out of order), deduplicated by sequence
    number (a USB replug can replay frames); a window runs from each `PM: suspend entry` to its
    `PM: suspend exit`; a sequence gap inside a window makes that window unjudgeable:
    ```
    grep -a -E '^[0-9]+,[0-9]+,[0-9]+,[^;]*;' serial-ready.bin | sort -t, -k2,2n -u | awk -F, '
      { seq = $2 + 0 }
      /PM: suspend entry/ { s = 1; n++; gap = 0 }
      s && prev && seq != prev + 1 { gap = 1 }
      s && /Falling back to sysfs fallback/ { print "FALLBACK in window " n ": " $0 }
      /PM: suspend exit/ { if (s && gap) print "GAP in window " n; if (s) done++; s = 0 }
      { prev = seq }
      END { print "windows " n ", closed " done + 0; if (s) print "window " n " not closed (capture ended)" }'
    ```
    PASS for this item: no `FALLBACK` and no `GAP` line, and `closed` equals `windows`. A `GAP` or
    an unclosed window (other than the last one, cut by the deadline restart) with no `FALLBACK` line
    is INCONCLUSIVE for this item; any `FALLBACK` line is a FAIL (the fix did not hold).
  - no fallback at any time (boot or suspend) for the Wi-Fi or audio (abox) firmware (Sol sleepu-r3 R1 S1: in r2, ueventd
    served four abox files, `APBargeIn_AUDIO_SLSI.bin`, `SoundBoosterParam.bin`,
    `APDV_AUDIO_SLSI.bin`, `APBiBF_AUDIO_SLSI.bin`, from /vendor/firmware). Match the abox device
    prefix and the three Wi-Fi names explicitly:
    `grep -a -E '^[0-9]+,[0-9]+,[0-9]+,[^;]*;' serial-ready.bin | sort -t, -k2,2n -u | grep -a 'Falling back to sysfs fallback for:' | grep -a -c -E 'exynos9810-abox-boot|nvram\.txt_r02b_b2|bcmdhd_sta\.bin_b2|bcmdhd_clm\.blob'`
    prints 0. Before the first suspend, fallbacks for `regulatory.db` and `logstrs.bin` are
    expected (those files do not exist in /vendor/firmware; a failed load does not enter the
    firmware cache), so they are not counted; an awake-time `logstrs.bin` retry after a
    `PM: suspend exit` is outside every window above and is also not a finding.
  - suspends completed: `grep -a "sleep_ok evidence 2" first-return-pmsg.bin` shows
    `suspend_success=` greater than 0, and the plan lines are present
    (`grep -a "trial plan:" serial-ready.bin` as above).
  If any of these fails, the fix did not hold: report these lines with
  `grep -aE "Freezing user space processes|Last active Wakeup Source|PM: suspend entry" serial-ready.bin`
  (the verdicts below then read as they would; `int16-sleepu-r2`'s run had no plan lines and
  `suspend_success=0`).
- **Information only (not a finding):** `read descriptors` and `init: processing action
  (sys.usb.config=adb && sys.usb.ffs.ready=1)` about once a second for the whole boot are Lineage's
  adbd retrying its USB FunctionFS bind every second (`timed out while waiting for FUNCTIONFS_BIND,
  trying again` in logcat): PID1 owns the UDC, so Android's gadget never binds; adb runs over NCM/TCP.
  It raises no uevent and holds no wakeup source; adbd is frozen like any task during a suspend.

### Verdicts
Each attempt prints one line:

`trial plan: step N/2 attempt K: want s2idle|deep S s: s2idle+a slept+b early+c aborted+d refused+e suspended X ms back +Y ms from the alarm (fired F) wake irq I NAME wdt armed|not armed T s: PASS|RETRY|INCONCLUSIVE|FAIL[: reason]`

When the plan is done:

`trial plan: done: verdict=V: step1 s2idle 45s R1[:why], step2 deep 120s R2[:why] (cycles without a platform outcome n)`

**PASS (all of a, b, c)** needs all of:
- the summary `verdict=PASS`:
  - **step 1:** `s2idle+1`, suspended >= 40000 ms, back within -2000..+10000 ms of the alarm, wake
    irq `s2mps18-irq`;
  - **step 2:** `slept+1` (the platform completed deep), suspended >= 115000 ms, back within the
    same window, wake irq `s2mps18-irq`, `wdt armed 60 s`. A sleep longer than the 60 s the
    watchdog was armed for, resumed in the same boot, means no watchdog reset.
- (r10-r12, Sol R2 S13, R3 S18, R4 S23) the window check above shows `RTC wake: corroborated (arm #N,
  ...)` for the PASS attempt of step 1 and of step 2: the S-RTC alarm of that very suspend woke it.
- the serial shows, for step 2:
  - `PM: suspend entry (deep)`, `s3c2410-wdt ...: suspend: kept armed, timeout 60 s`,
    `sleep: deep: CPU_SUSPEND ...`;
  - after the wake, `deep cycle: slept ... N ms` with N >= 115000, then
    `resume: armed, timeout 30 s` (or `resume: found WTCON ...; restarting`, also fine), then
    `PM: suspend exit`;
  - for step 1, `PM: suspend entry (s2idle)` and `PM: suspend exit`.
- line 1 of `sleep_ok evidence` has `verdict=PASS`: the third sleep was deep, the deadline alarm
  woke it, `reason=deadline` (the build-47 criteria in the SLEEP_OK section above, unchanged in
  build-54 and build-60).
  `older=` on line 2 should show the two plan sleeps (`single/s2idle ...`, `single/deep-slept ...`).
The sleep verdict (a, b, c) above does not depend on charging. **Charging has its own verdict**
(Sol sleepu-r2 R2 S3):

**Charging PASS** (Sol sleepu R1 S1: a resumed kick alone is NOT enough), all of:
  - after step 2's `PM: suspend exit`, a successful restart line:
    `G-CHG-RESTART: charger restarted after CHG_DTLS ... restarts=N` or
    `G-CHG-RESTART: CHG set again (...)`;
  - after that restart line, a fresh sample confirming charging: a later
    `healthd: battery ... st=2 ... chg=u` line (st=2 = charging, chg=u = USB);
  - none of the restart-failure lines after step 2:
    `G-CHG-RESTART: charger restart (CHG_DTLS ...) failed`,
    `G-CHG-RESTART: setting CHG again (...) failed`.
  `charger wdt kick: resumed` may appear but proves nothing on its own: it is printed before the
  restart is attempted.
**Charging FAIL** (each is safe, charging just stays off for the boot, but each is a finding; the
sleep verdict is unaffected), any of:
  - a permanent kick fault: `CNFG_06 bits 7:2 changed since probe`, `CNFG_06 bits 7:2 changed by the
    kick`, or `CNFG_06 CHGPROT locked` (would mean the charger watchdog expiry changed CNFG_06);
  - a chg-49 safety stop: `chg-49: no safe charger state could be verified` or
    `chg-49: ... during the recovery: no kick and no CHG-on for the rest of the boot`;
  - a restart failure line from the list above.

**INCONCLUSIVE** (report; no verdict on that item; rerun the same pack):
- **Charging only:** neither Charging PASS nor Charging FAIL: e.g. a successful restart line but
  no later `healthd: battery ... st=2 ... chg=u` sample in the capture (the deadline came first),
  or no restart line and no fault line at all after step 2. Charging is INCONCLUSIVE; the sleep
  verdict stands on its own.
- **Summary `verdict=INCONCLUSIVE`.** The step's reason names the gap:
  - `suspended-time-short`: s2idle did not suspend timekeeping, or the sleep was cut;
  - `wake-irq-not-s2mps18`;
  - `watchdog-not-tested`: the watchdog was not armed in deep, or the sleep was not longer than its
    timeout;
  - `deep-demoted-to-s2idle`: the `deep request: s2idle instead, vetoes ...` line names the veto;
    `usb-host` must not appear;
  - `deep-refused`: the `deep cycle: refused: <check>` line names it, e.g.
    `usb-phy-not-isolated`;
  - `woken-before-the-alarm`: another wake source, three times;
  - `not-run`: the deadline came first.
- **`RTC wake: INCONCLUSIVE (...)`** (r10-r12) on the window of a step's PASS attempt: the summary may
  say PASS, but the alarm wake is not corroborated; the sleep verdict is INCONCLUSIVE.
- **The summary is missing** from the serial capture and the pmsg, with no reset in between:
  Android did not suspend. Report the helper log; its `wake locks held` shows the holder.
- **PID1's `verdict=INCONCLUSIVE:<reason>`**: its own criteria, except with `reason=sleep-error`
  on the same line: that is a FAIL (below), and it overrides the INCONCLUSIVE verdict.

**FAIL** (report at once):
- **A step `FAIL: alarm-did-not-wake`:** the phone slept past its alarm by more than 10 s. The S-RTC
  did not wake it from that mode: S-RTC is not ready for the daily.
- **Watchdog reset in deep (F5, a daily blocker).** The signs:
  - the serial and the pmsg end after `sleep: deep: CPU_SUSPEND ...` of step 2, with no
    `deep cycle: slept` and no `trial plan: done`;
  - no `sleep_ok evidence` lines in `first-return-pmsg.bin`;
  - the phone came back to Lineage about 60-70 s after the deep entry (shim bounce), not at the
    deadline;
  - `reset-reason.txt` shows the watchdog reset.
- **PID1's `reason=sleep-error`** in the evidence (or `independent timer event=2 reason=5`), even
  though line 1 says `verdict=INCONCLUSIVE:not-the-deadline`: the timer still ended the trial early.
  Report with `timer_eintr=`, and the errno from `independent timer event=2 reason=5 errno=N` if it
  was captured (PID1 may not print it before the restart; then the errno is unknown). The fix did
  not hold, or the wrong pack ran: check `recovery.img` is `0d8e9b9d`.
- **Any other reset or hang:** the phone back before the deadline without the PID1 evidence lines,
  or not back at all within `RETURN_SECS`: follow **If the phone hangs (r4-r12)** above (Power +
  Volume Down if it is still hung, boot Lineage, restore RECOVERY by hand and verify `8763860c`).
